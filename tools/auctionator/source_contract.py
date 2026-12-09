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
