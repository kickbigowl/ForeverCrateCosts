"""Check identifiers in the pinned distribution; fail visibly on upstream drift."""
import hashlib
from pathlib import Path
import sys
root=Path(sys.argv[1])
required={
    "Auctionator.toc":["## Version: 359","AUCTIONATOR_PRICE_DATABASE"],
    "Source/Database/Mixin.lua":["function Auctionator.DatabaseMixin:SetPrice","priceData.m = buyoutPrice","priceData.a[daysSinceZero]","GetScanDay()"],
    "Source/Variables/Main.lua":["VERSION_KEY_SERIALIZED = 8","SerializeCBOR","DeserializeCBOR","suffixes","realmData.version = 2"],
    "Source/API/v1/GetAuctionPrice.lua":["GetAuctionPriceByItemID"],
    "Source/API/v1/GetAuctionAge.lua":["GetAuctionAgeByItemID"],
    "Source_ModernAH/API/v1/RegisterForDBUpdate.lua":["PricesProcessed","ScanComplete","callback()"],
    "Source_ModernAH/FullScan/Mixins/Frame.lua":["TimeOfLastReplicateScan","replicateInfo","ScanComplete, fixedScanData"],
    "Source/Utilities/EventBusMixin.lua":["listener:ReceiveEvent(eventName, ...)"],
}
for name, tokens in required.items():
    raw=(root/name).read_bytes()
    source=raw.decode("utf-8-sig")
    for t in tokens:
        if t not in source:
            raise ValueError(f"{name}: missing expected identifier {t}")
    print(f"{hashlib.sha256(raw).hexdigest()}  {name}")

for i,line in enumerate((root/"Source/Database/Mixin.lua").read_text().splitlines()[:32],1):
    if "GetScanDay" in line or "daysSinceZero" in line or "cutoffDay" in line:
        print("359 day selection",i,line.strip())
