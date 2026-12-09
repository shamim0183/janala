"""Patches the generated iOS Info.plist for Janala Next (BDIX HTTP local networking,
QR camera permission, and display name)."""
from pathlib import Path
import plistlib

plist_path = Path("ios/Runner/Info.plist")
with plist_path.open("rb") as f:
    data = plistlib.load(f)

data["CFBundleDisplayName"] = "Janala Next"
data["CFBundleName"] = "Janala Next"
# BDIX FTP & ISP IPTV servers use plain HTTP on local/BDIX IPv4 addresses
data["NSAppTransportSecurity"] = {
    "NSAllowsArbitraryLoads": True,
    "NSAllowsLocalNetworking": True,
}
data["NSCameraUsageDescription"] = "Camera is used to scan QR codes for syncing your Watchlist across devices."
data["NSLocalNetworkUsageDescription"] = "Local network access is used to connect to your ISP BDIX FTP and Live TV servers."

with plist_path.open("wb") as f:
    plistlib.dump(data, f)

print("Patched ios/Runner/Info.plist for Janala Next (BDIX HTTP + Camera + Local Network)")
