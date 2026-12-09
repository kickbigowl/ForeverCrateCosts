"""Read the price database from WoW SavedVariables as data. Never load Lua code."""
import argparse
import csv
import io
import json
import math
import pathlib
import re
import sys
import cbor2


class TableReader:
    token = re.compile(rb'\s+|--[^\r\n]*|"(?:\\[\s\S]|[^"\\])*"|\'(?:\\[\s\S]|[^\'\\])*\'|-?\d+(?:\.\d+)?(?:[eE][+-]?\d+)?|[A-Za-z_]\w*|[{}=,;\[\]]')
    escapes = {ord(c): v for c, v in zip('abfnrtv', (7, 8, 12, 10, 13, 9, 11))}

    def __init__(self, data):
        hit = re.search(rb'(?m)^AUCTIONATOR_PRICE_DATABASE\s*=\s*(?=\{)', data)
        if not hit:
            raise ValueError("Missing AUCTIONATOR_PRICE_DATABASE")
        self.data, self.pos = data, hit.end()
        self.current = self.next()

    def next(self):
        while self.pos < len(self.data):
            match = self.token.match(self.data, self.pos)
            if not match:
                raise ValueError(f"Unexpected token at byte {self.pos}")
            self.pos = match.end()
            token = match[0]
            if not token.isspace() and not token.startswith(b'--'):
                return token
        return None

    def take(self, expected=None):
        value = self.current
        if expected is not None and value != expected:
            raise ValueError(f"Expected {expected!r} near {self.pos}")
        self.current = self.next()
        return value

    def string(self, token):
        def replace(m):
            code = m[1]
            if code.isdigit():
                return bytes([int(code)])
            if code[:1] == b'x' and len(code) == 3:
                return bytes([int(code[1:], 16)])
            if code in (b'\r\n', b'\n', b'\r'):
                return b'\n'
            return bytes([self.escapes.get(code[0], code[0])])
        return re.sub(rb'\\(\d{1,3}|x[\da-fA-F]{2}|\r\n|[\s\S])', replace, token[1:-1])

    def value(self):
        if self.current == b'{':
            self.take()
            result, index = {}, 1
            while self.current != b'}':
                if self.current == b'[':
                    self.take()
                    key = self.value()
                    self.take(b']')
                    self.take(b'=')
                elif self.current and re.fullmatch(rb'[A-Za-z_]\w*', self.current) and self.current not in (b'true', b'false', b'nil'):
                    key = self.take()
                    self.take(b'=')
                else:
                    key, index = index, index + 1
                if key in result:
                    raise ValueError("Duplicate Lua key")
                result[key] = self.value()
                if self.current in (b',', b';'):
                    self.take()
                elif self.current != b'}':
                    raise ValueError("Missing table separator")
            self.take(b'}')
            return result
        tok = self.take()
        if not tok:
            raise ValueError("Unexpected EOF")
        if tok[:1] in (b'"', b"'"):
            return self.string(tok)
        if tok in (b'true', b'false', b'nil'):
            return {b'true': True, b'false': False, b'nil': None}[tok]
        try:
            return int(tok)
        except ValueError:
            return float(tok)


def mapping(value):
    if isinstance(value, bytes):
        stream = io.BytesIO(value)
        value = cbor2.load(stream)
        if stream.read(1):
            raise ValueError("Trailing CBOR data")
    if isinstance(value, list):
        value = dict(enumerate(value, 1))
    if not isinstance(value, dict):
        raise ValueError("Expected map")
    return {(k.decode("utf8") if isinstance(k, bytes) else k): v for k, v in value.items()}


def unpack_market(raw):
    obj = mapping(raw)
    if not obj.get("serialized"):
        return obj
    out = {}
    parts = sorted(k for k in obj if type(k) is int)
    if parts != list(range(1, len(parts)+1)):
        raise ValueError("Non-contiguous CBOR parts")
    for n in parts:
        part = unpack_market(obj[n])
        if out.keys() & part.keys():
            raise ValueError("Duplicate market key across parts")
        out.update(part)
    return out


def number(value):
    if type(value) not in (int, float) or not math.isfinite(value) or value < 0:
        raise ValueError("Invalid nonnegative number")
    return value


def decode(data):
    db = mapping(TableReader(data).value())
    if db.pop("__dbversion", None) != 8:
        raise ValueError("Unsupported database version")
    markets = {}
    for market, raw in db.items():
        doc = unpack_market(raw)
        items = {}
        for key, entry in doc.items():
            if key in ("version", "suffixes"):
                continue
            rec = mapping(entry)
            if "pending" in rec:
                raise ValueError("Pending migration: open and save with Auctionator 359 first")
            fields = {}
            for field in ("a", "h", "l"):
                series = mapping(rec.get(field, {}))
                fields[field] = {str(int(k)): number(v) for k, v in series.items()}
                if len(series) != len(fields[field]):
                    raise ValueError("Duplicate numeric day")
            if set(fields["l"]) - set(fields["h"]):
                raise ValueError("Daily low without high")
            items[str(key)] = {"m": number(rec["m"]), **fields}
        markets[str(market)] = items
    return markets


def differences(old, new):
    for market in sorted(old.keys() | new.keys()):
        left, right = old.get(market, {}), new.get(market, {})
        for key in sorted(left.keys() | right.keys()):
            a, b = left.get(key), right.get(key)
            if a != b:
                yield {"market": market, "key": key, "before": a and a["m"], "after": b and b["m"],
                       "kind": "removed" if b is None else "added" if a is None else
                       "price" if a["m"] != b["m"] else "history"}


def export(db, out):
    out.mkdir(parents=True, exist_ok=True)
    (out/"prices.json").write_text(json.dumps(db, ensure_ascii=False, sort_keys=True, indent=2), encoding="utf8")
    with (out/"prices.csv").open("w", newline="", encoding="utf8") as f:
        writer = csv.writer(f)
        writer.writerow(["market", "db_key", "last_unit_copper", "day", "low", "high", "max_quantity"])
        for market, items in sorted(db.items()):
            for key, rec in sorted(items.items()):
                for day in sorted(rec["h"], key=int) or [None]:
                    high = rec["h"].get(day)
                    writer.writerow([market, key, rec["m"], day, rec["l"].get(day, high), high, rec["a"].get(day)])


if __name__ == "__main__":
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("save", type=pathlib.Path)
    p.add_argument("--out", type=pathlib.Path)
    p.add_argument("--compare", type=pathlib.Path, help="Older save")
    args = p.parse_args()
    db = decode(args.save.read_bytes())
    if args.out:
        export(db, args.out)
    if args.compare:
        print(json.dumps(list(differences(decode(args.compare.read_bytes()), db)), ensure_ascii=False))
    else:
        print(sum(map(len, db.values())), "market keys validated")
