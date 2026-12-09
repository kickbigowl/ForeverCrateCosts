# Importing private market observations

Use Python 3.10+ and install tools/auctionator/requirements.txt in a virtual environment. Run `python tools/auctionator/market.py /private/Auctionator.lua --compare /private/Auctionator.lua.bak --out /private/export`. The reader parses the price table as binary-safe literals without executing the file. Failures on unknown versions or pending migrations are explicit. JSON preserves composite keys. CSV exports daily aggregates. A change to history without a change to m is reported separately.

Keep original saves, account folders, settings and exports containing market names outside Git. To extend the public preview, use only numeric IDs in the FCC catalogue, last unit price and daily numeric observations, omit the realm/account name and record the verification method. Never load these files from the TOC.
