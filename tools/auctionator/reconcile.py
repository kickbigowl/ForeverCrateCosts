"""Compare both original saves with the supplied preliminary JSON and daily CSV."""
import argparse
import csv
import hashlib
import json
from pathlib import Path
from market import decode, differences

def run(current, backup, decoded, prices):
    previous=json.loads(decoded.read_text(encoding="utf-8-sig"))
    market=previous["realm"]
    data=[]
    for path, key in [(current,"current"),(backup,"backup")]:
        raw=path.read_bytes()
        result=decode(raw)
        actual=result[market]
        expected={}
        for item,record in previous[key].items():
            if item in ("suffixes","version"):
                continue
            expected[item]={k:dict(record.get(k,{}) or {}) for k in ("a","h","l")}
            expected[item]["m"]=record["m"]
        if actual!=expected:
            raise ValueError(f"{key}: decoded rows or day series differ from JSON")
        data.append(result)
        print(key, len(actual), "item keys;", len(raw), "bytes; SHA-256",hashlib.sha256(raw).hexdigest())
    with prices.open(encoding="utf-8-sig",newline="") as stream:
        dialect=csv.Sniffer().sniff(stream.read(1024),delimiters=",;\t")
        stream.seek(0)
        observed=[(r["item_id"],r["history_key"],float(r["m_copper"]),float(r["h_copper"]),
                   float(r["a_raw"]) if r["a_raw"] else None) for r in csv.DictReader(stream,dialect=dialect)]
    rows=[(id,day,r["m"],hi,r["a"].get(day)) for id,r in data[0][market].items() for day,hi in r["h"].items()]
    if sorted(rows)!=sorted(observed):
        raise ValueError("CSV differs from current source")
    changed=list(differences(data[1],data[0]))
    print(len(rows),"CSV rows verified;",sum(r["kind"]=="price" for r in changed),"changed last prices")

if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for name in ("current","backup","decoded","prices"):
        p.add_argument(name,type=Path)
    run(**vars(p.parse_args()))
