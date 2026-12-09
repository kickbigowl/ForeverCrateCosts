"""Fetch pinned external test inputs into an isolated runner directory."""
import hashlib
import pathlib
import sys
import urllib.request
import zipfile

out = pathlib.Path(sys.argv[1])
out.mkdir(parents=True, exist_ok=True)
name = "Auctionator-359.zip"
url = "https://github.com/curseforge-mirror/auctionator/releases/download/v2026.12.09.09.35/" + name
archive = out / name
urllib.request.urlretrieve(url, archive)
digest = hashlib.sha256(archive.read_bytes()).hexdigest()
if digest != "a423e99ef0620ecaafa543b3edd26d885220f3a7217992c5bf2256121c76a2b8":
    raise ValueError(f"Unexpected Auctionator archive SHA-256 {digest}")
with zipfile.ZipFile(archive) as z:
    z.extractall(out)
ui = "Interface/AddOns/Blizzard_AuctionHouseUI/Shared/Blizzard_AuctionHouseFrame.lua"
dest = out / ui
dest.parent.mkdir(parents=True, exist_ok=True)
urllib.request.urlretrieve("https://raw.githubusercontent.com/Gethe/wow-ui-source/733304ddcbc8d5253be566457fd2e95f59985d76/" + ui, dest)
print("Pinned Auctionator package:", digest)
for p in sorted((out/"Auctionator").rglob("*")):
    if p.is_file() and any(x in str(p.relative_to(out)).lower() for x in
                           ("database", "fullscan", "/api/", "libahtab.lua", "cbor", ".toc")):
        print(p.relative_to(out))
