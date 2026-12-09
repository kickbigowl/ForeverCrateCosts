"""Print relevant definitions with package-relative paths for a local Auctionator build."""
import pathlib
import re
import sys
root = pathlib.Path(sys.argv[1])
choices = (
    "Source/Database/Mixin.lua", "Source/API/v1/GetAuctionAge.lua",
    "Source/API/v1/GetAuctionPrice.lua", "Source_ModernAH/API/v1/RegisterForDBUpdate.lua",
    "Source_ModernAH/FullScan/Events.lua", "Source_ModernAH/FullScan/Mixins/Frame.lua",
)
terms = re.compile(r"function |\.Price|\.History|\.Last|\.Low|\.High|\.Quant|\.Seen|\.Min|\.Max|\.h\b|\.a\b|\.m\b|\.l\b|CBOR|RegisterForDBUpdate|DBUpdated|ScanComplete|PricesUpdated|GetDay|time\(|time\s*=|DATABASE_PRICE|\[.*DAY|\[.*PRICE")
for path in sorted(root.rglob("*")):
    if path.suffix not in (".lua", ".toc") or "Libs" in str(path.relative_to(root)):
        continue
    rel = path.relative_to(root).as_posix()
    lines = path.read_text(encoding="utf-8-sig", errors="replace").splitlines()
    for i, line in enumerate(lines, 1):
        chosen = rel in choices and terms.search(line)
        if chosen or any(s in line for s in ("CBOR:", "CBOR.", "AUCTIONATOR_PRICE_DATABASE", "DBKey", "PRICE_HISTORY_DAYS", "GetDayKey", "FullScanComplete", "SCAN_DAY", "PRICE_HISTORY_LENGTH", "## Version:", "134500")):
            print(f"{rel}:{i}  {line.strip()}")

# Trace the save envelope and scan payload. These are the wire-contract operations
# that a reader/adapter must recognize when testing a different release.
window = {"Source/Variables/Main.lua": [(1,46),(110,135),(150,257)],
          "Source/Database/Mixin.lua": [(14,56),(103,142),(186,207)],
          "Source_ModernAH/API/v1/RegisterForDBUpdate.lua": [(8,32)],
          "Source_ModernAH/FullScan/Mixins/Frame.lua": [(218,288)],
          "Source_ModernAH/IncrementalScan/Mixins/Frame.lua": [(90,143)]}
for rel, ranges in window.items():
    lines = (root/rel).read_text(encoding="utf-8-sig").splitlines()
    for lo, hi in ranges:
        for i in range(lo, min(hi, len(lines))+1):
            line = lines[i-1].strip()
            if line and not line.startswith("--") and line not in {"end", "else", "})", "end)", "}"}:
                print(f"contract {rel}:{i}  {line}")

for p in root.rglob("*.lua"):
    rel = p.relative_to(root).as_posix()
    if rel.endswith("FullScan/Mixins/Frame.lua") and "Modern" in rel or ("EventBus" in rel and "Libs" not in rel) or rel.endswith("Variables/Main.lua"):
        for i, line in enumerate(p.read_text(encoding="utf-8-sig").splitlines(), 1):
            if any(k in line for k in ("ReceiveEvent", "function Auctionator.EventBus", "replicateInfo =", "itemLink =", "scanData[", "TimeOfLastReplicateScan", "self.state =", "GetConnectedRealmRoot", "UnitFactionGroup", "GetRealmName", "GetRegionalRulesetName")):
                print(f"wire {rel}:{i}  {line.strip()}")
