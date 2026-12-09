"""Build the offline catalogue/check archive from the addon and a pinned Forever client export."""
import argparse
import csv
import hashlib
import io
import json
import random
import re
import shutil
import subprocess
import urllib.request
from collections import defaultdict
from pathlib import Path
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo

ROOT = Path(__file__).resolve().parents[1]
ADDON = ROOT / "ForeverCrateCosts"
BUILD = "1.60.1.71309"
DB_URL = "https://wago.tools/db2/{table}/csv?build=" + BUILD
SOURCES = {"Item.csv": DB_URL.format(table="Item"),
           "ItemSparse.csv": DB_URL.format(table="ItemSparse"),
           "ItemSparse-ru.csv": DB_URL.format(table="ItemSparse") + "&locale=ruRU"}


def csv_bytes(rows, delimiter=",", bom=False):
    stream = io.StringIO(newline="")
    writer = csv.DictWriter(stream, fieldnames=list(rows[0]), delimiter=delimiter, lineterminator="\n")
    writer.writeheader()
    writer.writerows(rows)
    return stream.getvalue().encode("utf-8-sig" if bom else "utf-8")


def sha(data):
    return hashlib.sha256(data).hexdigest()


def source_rows(cache, ids):
    tables, provenance = {}, {}
    cache.mkdir(parents=True, exist_ok=True)
    for name, url in SOURCES.items():
        path = cache / name
        if not path.exists():
            with urllib.request.urlopen(url, timeout=90) as response:
                data = response.read()
            if "ID" not in next(csv.reader(io.StringIO(data.decode("utf-8-sig")))):
                raise ValueError(f"{url} did not return a DB2 export")
            path.write_bytes(data)
        data = path.read_bytes()
        selected = {int(row["ID"]): row for row in csv.DictReader(io.StringIO(data.decode("utf-8-sig")))
                    if int(row["ID"]) in ids}
        if selected.keys() != ids:
            raise ValueError(f"{name}: missing IDs {sorted(ids - selected.keys())}")
        tables[name] = selected
        provenance[name] = {"url": url, "sha256_full_csv": sha(data)}
    return tables, provenance


def summary(prices):
    previous = [p for p in prices[:-1] if p is not None and p > 0]
    mean = sum(previous)/len(previous) if previous else None
    current = prices[-1]
    delta = (current/mean-1)*100 if current is not None and mean else None
    return {**{f"visit_{i+1}": v for i, v in enumerate(prices[:-1])}, "current": current,
            "samples": len(previous), "mean_copper": round(mean, 6) if mean else None,
            "change_percent": round(delta, 6) if delta is not None else None}


def build(cache, output):
    lua = shutil.which("lua") or shutil.which("texlua")
    if not lua:
        raise SystemExit("Install Lua 5.1+ or texlua to read the addon catalogue.")
    usage_text = subprocess.check_output([lua, "verification/export.lua"], cwd=ROOT, encoding="utf-8")
    uses = list(csv.DictReader(io.StringIO(usage_text), delimiter="\t"))
    by_item, by_entry = defaultdict(list), defaultdict(list)
    for u in uses:
        by_item[int(u["item_id"])].append(u)
        by_entry[int(u["entry_id"])].append(u)
        u["wowhead_item"] = "https://www.wowhead.com/forever/item=" + u["item_id"]
        u["wowhead_quest"] = ("https://www.wowhead.com/forever/quest=" + u["quest_id"]) if u["quest_id"] else ""
    client, provenance = source_rows(cache, set(by_item))
    history_code = (ADDON / "History.lua").read_text()
    limit = int(re.search(r"M\.historyLimit\s*=\s*(\d+)", history_code)[1])
    version = re.search(r"^## Version: (.+)$", (ADDON / "ForeverCrateCosts.toc").read_text(), re.M)[1]
    items, price_rows, all_prices = [], [], {}
    for item_id, links in sorted(by_item.items()):
        s, ru, base = (client[t][item_id] for t in ("ItemSparse.csv", "ItemSparse-ru.csv", "Item.csv"))
        for link in links:
            if link["role"] == "writ" and s["StartQuestID"] != link["quest_id"]:
                raise ValueError(f"Writ {item_id} starts {s['StartQuestID']} instead of {link['quest_id']}")
        quantities = sorted({int(u["quantity"]) for u in links})
        buy, stack = int(s["BuyPrice"]), int(s["VendorStackCount"])
        scannable = any(u["bound"] == "0" for u in links)
        if buy > 0 and stack <= 0:
            raise ValueError(f"Bad vendor stack for {item_id}")
        row = dict(item_id=item_id, name_ru=ru["Display_lang"], name_en=s["Display_lang"],
                   addon_labels_ru=" | ".join(sorted({u["item_label_ru"] for u in links})),
                   addon_labels_en=" | ".join(sorted({u["item_label_en"] for u in links})),
                   roles=" | ".join(sorted({u["role"] for u in links})),
                   needed_quantities=" | ".join(map(str, quantities)), addon_scannable=int(scannable),
                   item_level=s["ItemLevel"], required_level=s["RequiredLevel"], quality_id=s["OverallQualityID"],
                   class_id=base["ClassID"], subclass_id=base["SubclassID"], inventory_type=base["InventoryType"],
                   icon_file_id=base["IconFileDataID"], binding_id=s["Bonding"], max_stack=s["Stackable"],
                   starts_quest_id=s["StartQuestID"], buy_price_pack_copper=buy,
                   vendor_pack_size=stack, sell_price_unit_copper=s["SellPrice"], wowhead=links[0]["wowhead_item"])
        items.append(row)
        rng = random.Random(item_id)
        # One draw per item/visit, shared across every requested quantity.
        packs = [rng.randint(buy, buy*3//2) if buy and scannable else None for _ in range(limit+1)]
        for q in quantities:
            series = [(p*q+stack-1)//stack if p is not None else None for p in packs]
            all_prices[item_id, q] = series
            price_rows.append(dict(item_id=item_id, quantity=q, **summary(series)))

    totals = []
    for entry_id, uses_here in by_entry.items():
        parent, *options = uses_here
        assert parent["slot"] == "0" and int(parent["item_id"]) == entry_id
        for owned in (False, True):
            series = []
            for i, price in enumerate(all_prices[entry_id, 1]):
                box = 0 if owned else price
                choices = [all_prices[int(o["item_id"]), int(o["quantity"])][i] for o in options]
                choices = [c for c in choices if c is not None]
                series.append(box+min(choices) if box is not None and choices else None)
            totals.append(dict(entry_id=entry_id, owned=int(owned), **summary(series)))

    files = {"items.csv": csv_bytes(items, ";", True), "uses.csv": csv_bytes(uses, ";", True),
             "prices.tsv": csv_bytes(price_rows, "\t"), "totals.tsv": csv_bytes(totals, "\t"),
             "check.lua": (ROOT/"verification/check.lua").read_bytes(),
             "README.txt": (ROOT/"verification/README.txt").read_bytes()}
    for name in ("Item.csv", "ItemSparse.csv"):
        # Retain all numeric fields. The human-readable English and Russian names are in items.csv.
        records = [{k: v for k, v in row.items() if not k.endswith("_lang")}
                   for _, row in sorted(client[name].items())]
        files["db2/" + name] = csv_bytes(records)
    for name in ("Data.lua","Quests.lua","Locations.lua","Pricing.lua","History.lua"):
        files["ForeverCrateCosts/"+name] = (ADDON/name).read_bytes()
    manifest = dict(addon_version=version, interface=int(re.search(r"^## Interface: (\d+)", (ADDON/"ForeverCrateCosts.toc").read_text(),re.M)[1]),
                    client_build=BUILD, previous_visits=limit, items=len(items), uses=len(uses), entries=len(by_entry),
                    quantity_pairs=len(price_rows), items_with_positive_buyprice=sum(i["buy_price_pack_copper"]>0 for i in items),
                    scannable_items=sum(i["addon_scannable"] for i in items), source_tables=provenance,
                    sha256={k:sha(v) for k,v in sorted(files.items())})
    files["manifest.json"]=(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n").encode()
    output.parent.mkdir(parents=True, exist_ok=True)
    with ZipFile(output,"w") as z:
        for name,data in sorted(files.items()):
            info=ZipInfo(name)
            info.create_system=3
            info.external_attr=0o100644 << 16
            z.writestr(info,data,compress_type=ZIP_DEFLATED,compresslevel=9)
    print(f"{output}: {len(items)} items, {len(uses)} uses, {len(price_rows)} quantity pairs, {len(totals)} totals")


if __name__ == "__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--cache",type=Path,required=True,help="Directory for CSV exports of build " + BUILD)
    parser.add_argument("--output",type=Path,default=ROOT/"verification/catalog-check.zip")
    args=parser.parse_args()
    build(args.cache,args.output)
