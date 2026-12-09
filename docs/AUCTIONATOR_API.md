# Auctionator 359 and the Forever client

The tested distribution is Auctionator-359.zip (CurseForge 10115300, published 2026-12-07, Forever 1.60.1). dependencies.py pins the mirror by SHA-256. The package TOC reads 359. A machine's installed version is obtained from C_AddOns.GetAddOnMetadata("Auctionator","Version"). Neither database format number is the addon version.

| Location in package | Contract |
|---|---|
| Source/API/v1/GetAuctionPrice.lua and GetAuctionAge.lua | Pass caller string and numeric item ID. The price is the last observed low unit buyout. Age uses integer scan days. Both can be absent. |
| Source_ModernAH/API/v1/RegisterForDBUpdate.lua | The public callback takes no arguments and fires for incremental PricesProcessed and full ScanComplete. It supplies neither unique ID nor coverage. Use it for cache invalidation. |
| Source_ModernAH/FullScan/Mixins/Frame.lua:220–285 | A full replicate scan computes buyout divided by count, removes zero buyouts, maps equipment variants and updates the DB before emitting ScanComplete with a dense list of observed listings. Same-day scans can differ. Cancellation does not establish a completed observation. |
| Source/Database/Mixin.lua | m = last minimum unit buyout, h[day] = highest observed minimum, l[day] = optional lower observed minimum, a[day] = highest observed total available units. Use h as Auctionator's display fallback for absent l. a is a day maximum, unsuitable for current stock. Fractions of copper can arise from stack division. |
| Source/Constants/Main.lua and Config/Main.lua | day = floor((time() - local epoch 2020-01-01 at midnight)/86400). Default history option 21 days. Cutoff is computed on DB initialization and cleanup is tied to updates. It is not a permanent per-scan ledger or a guaranteed exact retention count. |
| Source/Variables/Main.lua | Outer __dbversion 8, realm-level version 2 and suffixes flags. Connected realm/ruleset and faction handling is client-dependent. Preserve the actual realm key in private exports. Basic item IDs are usually decimal strings. gr: keys represent specialized variants. Keep unknown composite keys intact. Realm records may be plain, serialized CBOR or a table with serialized=true and numbered CBOR chunks. Tables are merged in sequence. |
| Source/Database/Mixin.lua:103–140 | Group by DB key, sum availability and select minimum. A partial lookup may update just a subset of items. A cached minimum is an estimate; listings, indivisible stacks and owner exclusions require the separate targeted checkout mode. |

The supplied decoded JSON has 45 item keys in each version. The 84 current (item,day) rows exactly match the CSV for m, h and a. Fourteen last prices differ between the two exports. Only the six IDs used by FCC are included in data/market/observed.json. The two saves cannot reconstruct the last ten individual scans. Reading the supplied binary originals byte-for-byte remains a separate verification step.

Sources: [upstream distribution](https://www.curseforge.com/wow/addons/auctionator/files/10115300), [mirror release](https://github.com/curseforge-mirror/auctionator/releases/tag/v2026.12.09.09.35), [source contract and both integration runs](https://github.com/kickbigowl/ForeverCrateCosts/actions/runs/48291092209).
