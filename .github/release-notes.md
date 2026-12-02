Smokey is a grey-and-white desktop cat that walks along your screen, naps, climbs your windows and reacts when you click him. Fully offline: no account, no network requests, no telemetry.

## Install

**macOS 12 or newer** (Apple silicon and Intel)

1. Download `Smokey-macOS.zip`, unzip it, and drag `Smokey.app` to Applications.
2. Smokey isn't signed with a paid Apple Developer ID, so the first launch needs one confirmation. Open it, close the warning, then go to **System Settings → Privacy & Security** and click **Open Anyway**.
   Or, in Terminal: `xattr -dr com.apple.quarantine /Applications/Smokey.app`
3. He lives in the menu bar (no Dock icon). Everything is in the cat-face menu.

**Windows 10/11** (64-bit)

1. Download `Smokey-Windows-x64.zip`, unzip it, and run `SmokeyPet.exe`. No .NET install needed.
2. The exe isn't code-signed, so SmartScreen may say "Windows protected your PC". Click **More info → Run anyway**.
3. Controls are in the system-tray icon.

Prefer to build it yourself? The README has the two commands, and `SHA256SUMS.txt` lets you check the downloads.
