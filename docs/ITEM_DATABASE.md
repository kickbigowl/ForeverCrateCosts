# Catalogue evidence

The indexed reference in data/reference/catalog.json maps 434 client item IDs and 190 entries. Option pairs are [item ID, quantity]. Runtime uses the original Data, Quests and Locations modules. tools/validation/catalog.py compares all entry relations and counts against Lua loaded in TOC order and verifies the hashes of the pinned DB2 extracts. The archival fixture remains reproducible for v1.5.1.

Quality, class, stack, binding, names, base buy pack amount and unit sell amount are client fields from build 1.60.1.71309. A positive BuyPrice on its own does not identify a seller. vendorOffer is null unless confirmed independently. The 2447 listing was cross-checked against QuestCore Forever and Efficient Games on 2026-12-09. Rewards, reputation conditions, alternate acquisition sources and unconfirmed NPCs have unknown status unless explicitly supplied by a linked source. An empty option list is valid for a direct delivery. Quest 94357 still lacks a turn-in in the consulted Everloot observations. The live client export archive supplies provenance and exact input hashes. [QuestCore](https://questcorehq.com/wowdb/forever/item/2447/peacebloom) · [Everloot](https://everloot.app) · [Wago DB2](https://wago.tools/db2/ItemSparse?build=1.60.1.71309)

## Writ reputation

The December 8 hotfix makes each Craftsman’s Writ a one-time quest per character. The 45 Journeyman writs grant 175 base reputation, the 60 Expert writs grant 225 and the 45 Artisan writs grant 300. The comparison uses (writ buyout + full required goods cost) × 100 / base reputation, before display rounding. The required goods and the writ are both valued even if already in bags. [Blizzard hotfix](https://us.forums.blizzard.com/en/wow/t/2403040/1)

The entry level is the minimum quest level for writs. Expert requires level 20 and Artisan requires 35 under the same hotfix. The archived DB2 item fields retain the client build values.
