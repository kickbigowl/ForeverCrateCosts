"""Build the runtime ZIP from its TOC and a self-contained offline preview."""
import argparse
import base64
import json
from pathlib import Path
import re
from zipfile import ZIP_DEFLATED, ZipFile, ZipInfo
ROOT=Path(__file__).resolve().parents[2]
ADDON=ROOT/"ForeverCrateCosts"
def build(out):
    toc=ADDON/"ForeverCrateCosts.toc"
    manifest=toc.read_text().splitlines()
    version=next(x.split()[-1] for x in manifest if x.startswith("## Version:"))
    paths=[toc]
    for line in manifest:
        name=line.strip()
        if not name or name.startswith("#"):
            continue
        if not re.fullmatch(r"[A-Za-z0-9_-]+\.lua",name):
            raise ValueError(f"Unvalidated runtime file: {name}")
        paths.append(ADDON/name)
    if len(set(paths))!=len(paths):
        raise ValueError("Duplicate TOC entry")
    out.mkdir(parents=True,exist_ok=True)
    target=out/f"ForeverCrateCosts-v{version}-forever.zip"
    with ZipFile(target,"w") as archive:
        for path in paths:
            entry=ZipInfo("ForeverCrateCosts/"+path.name,(2026,1,1,0,0,0))
            archive.writestr(entry,path.read_bytes(),compress_type=ZIP_DEFLATED)
    with ZipFile(target) as archive:
        assert archive.testzip() is None
        assert archive.namelist()==["ForeverCrateCosts/"+p.name for p in paths]
        for p in paths:
            assert archive.read("ForeverCrateCosts/"+p.name)==p.read_bytes()
    data={key:json.loads((ROOT/path).read_text()) for key,path in
          (("reference","data/reference/catalog.json"),("synthetic","data/synthetic/snapshots.json"),("real","data/market/observed.json"))}
    writs={entry["quest"]:entry for entry in data["reference"]["entries"].values() if entry["kind"]=="writ"}
    rewards=re.findall(r"questID=(\d+), rep=(\d+)",(ADDON/"Quests.lua").read_text())
    assert len(rewards)==len(writs) and {int(q) for q,_ in rewards}==writs.keys()
    for quest,rep in rewards:
        writs[int(quest)]["rep"]=int(rep)
    data["iconSlots"]=json.loads((ROOT/"preview/icon-slots.json").read_text())
    assert data["iconSlots"].keys()==data["reference"]["items"].keys()
    atlas=base64.b64encode((ROOT/"preview/item-icons.webp").read_bytes()).decode("ascii")
    template=(ROOT/"preview/index.html").read_text()
    assert template.count("__FCC_DATA__")==1
    (out/"ForeverCrateCosts-preview.html").write_text(template.replace("__FCC_ATLAS__",atlas).replace("__FCC_DATA__",json.dumps(data,ensure_ascii=False,separators=(",",":")).replace("<","\\u003c")),encoding="utf-8")
    print("PASS: game ZIP",target.name,len(paths),"runtime files; standalone preview built")
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--out",type=Path,default=ROOT/"dist")
    build(p.parse_args().out)
