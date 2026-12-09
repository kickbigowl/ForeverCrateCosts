"""Generate compact offline snapshots and controlled variations with a fixed PRNG."""
import argparse
import json
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
SEED=16001359
SCENARIOS=("baseline","growth","decline","spike","stable","missing","stale","repeat","partial","expensive","cheap","short")
def generate(ref, scenario="baseline"):
    state=SEED
    ids=sorted(map(int,ref["items"]))
    bases=[]
    for item in ids:
        offer=ref["items"][str(item)]["vendorOffer"]
        bases.append(offer["unitCopper"] if offer else 100 + item % 900)
    scans=[]
    for i in range(10):
        values=[]
        for j,base in enumerate(bases):
            state=(1664525*state+1013904223) % 2**32
            unit=base+state%(base//2+1)
            if scenario=="growth": unit=base+i*max(1,base//20)
            elif scenario=="decline": unit=base+(9-i)*max(1,base//20)
            elif scenario=="stable": unit=base
            elif scenario=="spike" and i==7: unit*=8
            elif scenario=="expensive": unit+=10**9
            elif scenario=="cheap": unit=1
            if (scenario=="missing" and (j+i)%3==0) or (scenario=="partial" and j%2==1): unit=None
            values.append(unit)
        s={"id":"sim-"+str(i+1),"time":1796083200+i*3600,"state":"stale" if scenario=="stale" else "current","prices":values}
        scans.append(scans[-1].copy() if scenario=="repeat" and i%2 else s)
    return {"kind":"synthetic","seed":SEED,"scenario":scenario,"ids":ids,"scans":scans[:2] if scenario=="short" else scans}
if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--scenario",choices=SCENARIOS,default="baseline")
    p.add_argument("--out",type=Path,required=True)
    a=p.parse_args()
    ref=json.loads((ROOT/"data/reference/catalog.json").read_text())
    a.out.write_text(json.dumps(generate(ref,a.scenario),separators=(",",":"))+"\n")
