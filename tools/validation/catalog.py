"""Reconcile the archived client catalogue with the currently loaded addon definitions."""
import csv
import hashlib
import io
import json
from pathlib import Path
import subprocess
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[2]
def verify():
    ref = json.loads((ROOT/"data/reference/catalog.json").read_text())
    with ZipFile(ROOT/"verification/catalog-check.zip") as z:
        manifest = json.loads(z.read("manifest.json"))
        for path, digest in manifest["sha256"].items():
            assert hashlib.sha256(z.read(path)).hexdigest() == digest, path
        items = list(csv.DictReader(io.StringIO(z.read("items.csv").decode("utf-8-sig")), delimiter=";"))
    assert set(ref["items"]) == {i["item_id"] for i in items}
    for i in items:
        r = ref["items"][i["item_id"]]
        for field, column in {"stack":"max_stack","quality":"quality_id","sellCopper":"sell_price_unit_copper","db2BuyPackCopper":"buy_price_pack_copper","classId":"class_id","subclassId":"subclass_id","binding":"binding_id","vendorPackSize":"vendor_pack_size","requiredLevel":"required_level"}.items():
            assert r[field] == int(i[column]), (i["item_id"], field)
        assert [r["ru"], r["en"]] == [i["name_ru"], i["name_en"]]
    usage = subprocess.check_output(["lua5.1","verification/export.lua"], cwd=ROOT, text=True)
    actual = {}
    for u in csv.DictReader(io.StringIO(usage), delimiter="\t"):
        if u["slot"] == "0":
            actual[u["entry_id"]] = {"kind":u["entry_kind"],"level":int(u["entry_level"]),
                "quest":int(u["quest_id"]) if u["quest_id"] else None,"turnIn":u["turn_in_en"] or None,
                "turnInRu":u["turn_in_ru"] or None,"bound":u["bound"]=="1","options":[]}
        else:
            actual[u["entry_id"]]["options"].append([int(u["item_id"]), int(u["quantity"])])
    assert actual == ref["entries"]
    print("PASS: reconciled", len(items), "client item records and", len(actual), "turn-ins")
if __name__ == "__main__":
    verify()
