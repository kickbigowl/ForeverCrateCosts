# ForeverCrateCosts development checkpoint

Baseline v1.5.1, commit 6fd58ebf721ca0d8f1a600995291e3dbfb72bf33. The stable ZIP and main branch remain available. Target: WoW Forever 1.60.1 (16001), Windows x64, ruRU/enUS. 

The baseline has six runtime Lua modules, no addon XML and one manifest. Data, Quests and Locations define crate alternatives, writs and direct deliveries. Pricing computes commodity checkout or a whole-stack minimum via dynamic programming. History compacts requested quantities. Main owns the auction tab, scanner, inventory, view state and Auctionator lookup. tests/auction.lua loads actual Forever frame methods and optionally LibAHTab. verification/catalog-check.zip is the existing offline reference archive.

## Baseline audit

|Priority|Evidence in v1.5.1|Consequence and change|
|---|---|---|
|High|Main.closeHistory flushes observations on close/logout, saveBook replaces individual IDs across searches|Several searches become one visit; expired observations can survive a failed refresh. Start a new record per completed operation and discard cancelled work.|
|High|Pricing.bagCounts indexes only entry[1]; rank sets owned box price to zero|Materials disappear and owned goods lose market value. Index option IDs, count stacks and calculate separate market and shortfall totals.|
|High|readCache reads price only at tab show, on source toggle or when changing catalogue|Updates during an open session can be missed. Add a filtered event-driven adapter.|
|High|release.yml publishes any new numeric version on main after unzip -t|Functional tests never gate publication. Use a candidate workflow with an explicit manifest allowlist.|
|Medium|M.visible and row.toggle require sortBy == "name"; searchEntry for crates indexes only their label|Expanding by price and finding a crate by ingredient are impossible.|
|Medium|Main.advance calls render after each item; render ranks and sorts the entire selected catalogue; search rerenders per keystroke|Concrete sources of work. Frame drops and input latency require a client profile for attribution.|
|Medium|LibAHTab hookup replaces the library button's click script; fallback assumes template registered a tab|Test both actual integration paths. Tab bug reported on older versions; reproduction on 1.5.1 pending.|
|Medium|Coin fallback uses texture paths; layout uses fixed widths and single-line totals|Fallback texture availability and clipping depend on client fonts/UI scale. Test text fallback and long amounts.|
|Medium|No SavedVariables schema or validation before indexing; settings are locals|Bad data can interrupt OnShow; choices reset on reload. Add migration and diagnostics.|
|Medium|First five modules plus scanner: no permanent OnUpdate; scanner ticker cancels on stop. Row controls already pooled.|Preserve lazy UI and measure closed-tab work separately.|
|Data|Baseline release lists 434 unique items and 159/160 quest locations. DB2 BuyPrice alone does not establish a vendor offer.|Reconcile reference archive and preserve unknown vendor, reward and objective fields.|

Commits from initialization through 1.2.1, coin/layout patches 1.2.2–1.2.4, writs and locations 1.3.x, native tab/scanner 1.4.0, visit history 1.5.0 and verification archive 1.5.1 were inspected. Nine releases start at 1.2.1. Next: verify Auctionator 359 package and run the inherited suite against pinned Forever frame code.

Baseline native tab integration passed on the pinned Forever frame. The first library job exposed a fixture path assumption: Auctionator 359 separates LibStub and LibAHTab. The harness now loads their actual paths. The verified archive digest and relevant upstream data/API definitions are recorded by CI.

Both inherited integration paths passed with the real library and pinned client source, including 960 basket checks per path. The market history in 359 is day-indexed, with separate last price and daily high, optional low and quantity. Source inspection located the full-scan payload and the shared DB update notification.

Added a binary-safe offline reader/validator/export/diff and a six-ID anonymized real fixture. The second JSON copy matches the first. All 84 current CSV rows match by key and day. Raw file readback is still outstanding. Next: isolate runtime scan capture and catalogue calculations.

Reconciled the existing reference archive into an ID-indexed machine-readable view with all 190 catalogue entries, 434 unique items and 436 relationships. Automated checks compare every entry to the live Lua tables. Unverified vendor offers remain null. Next: live snapshot and ownership integration.

Added source-separated scan statistics, bounded saves, a tracked-ID Auctionator full-scan listener, per-quantity checkout for owned inputs and an atomic shared-resource allocator. Native tab hookup and UI integration are the next checkpoint. Auctionator per-unit fractional estimates use a conservative ceiling in copper.

Runtime now commits targeted scans on completion, discards interrupted observations, reacts to Auctionator updates, and renders independent full and shortfall costs. Inventory events refresh visible material counts; bank counts are separate. Added /fcc diag, source-aware statistics, settings and a native-tab registry fallback. Adapted visit assertions to per-scan semantics; CI is the next check.

Added payload/corruption/allocation regressions, decoder fixtures, 10 reproducible synthetic snapshots for all 434 items and 12 scenario presets. Timed Lua batches at 1k/10k/50k are now part of CI. Next: interactive offline preview and installation artifact.

Added standalone bilingual-data Russian HTML preview with inventory editing, comparable history, source switching, variants and sorting; packaged the runtime from the TOC only. A Chromium interaction suite gates the candidate artifact. Completed earlier 50,000-listing capture benchmark: median 5.613 ms total CPU across batches, maximum individual batch 0.075 ms on the external runner.

Verified the standalone preview in Chromium and the nine-file ZIP. Added closed-tab operation counts, coalesced search/progress rendering, explicit source states, shortfall sorting and bank-independent scan diagnostics. Next: release gate, reference coverage and final reports.

Added upstream SetPrice execution, undefined-global lint, the repeatable candidate release gate, architecture, development, data format, performance and external test reports. Native client verification remains open.

Upstream 359 execution confirmed m/h/l/a on three same-day updates. The simulated midnight rollover differed from the initial expectation, so the test now prints the actual day selection and separately verifies a new session. Added a four-file, private reconciliation command.

Both original binary saves reconciled: 45 item keys each, all 84 current CSV rows and 14 changed last prices. The anonymized fixture matches all six overlapping IDs and twelve daily records. Fixed the filtered live scanner so an owned writ retains its full market quote alongside the actual shortfall. In-client verification remains open.
