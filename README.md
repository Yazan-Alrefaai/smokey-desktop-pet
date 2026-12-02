# Smokey Desktop Pet

<p align="center">
  <img src="preview/demo.gif" width="520" alt="Smokey, a grey-and-white cartoon cat, walks across a desk, blinks, twitches an ear, hops as if clicked, then walks back">
</p>

<p align="center">
  <a href="https://github.com/Yazan-Alrefaai/smokey-desktop-pet/releases/latest/download/Smokey-macOS.zip"><b>Download for macOS</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/Yazan-Alrefaai/smokey-desktop-pet/releases/latest/download/Smokey-Windows-x64.zip"><b>Download for Windows</b></a>
  &nbsp;·&nbsp;
  <a href="https://github.com/Yazan-Alrefaai/smokey-desktop-pet/releases/latest">All releases</a>
</p>

Smokey is a friendly grey-and-white desktop cat for **macOS and Windows**. Both
versions use the same rounded visual design, proportions, colors, personality,
and core behavior: walking, napping, pointer awareness, speech bubbles,
screen-edge climbing, app-window adventures, drag/drop physics, and local
controls.

The animation above is not a screen recording: it is rendered frame by frame by
the app's own drawing code (`preview/animation/`). If Smokey made you smile, a
star helps other people find him.

## Install

**macOS 12 or newer** (one app for Apple silicon and Intel): download
`Smokey-macOS.zip`, unzip, and drag `Smokey.app` to Applications. It isn't signed
with a paid Apple Developer ID, so the first launch needs one confirmation: open
it, close the warning, then **System Settings → Privacy & Security → Open
Anyway**. He lives in the menu bar, with no Dock icon.

**Windows 10/11, 64-bit**: download `Smokey-Windows-x64.zip`, unzip, and run
`SmokeyPet.exe`. No .NET install needed. If SmartScreen says "Windows protected
your PC", choose **More info → Run anyway**. Controls are in the tray icon.

Each release lists SHA-256 checksums, and both apps build from source with one
command (below).

![Smokey pose sheet](preview.png)

## Features

- Walks, pauses, naps, blinks, twitches his ears, and swishes his tail.
- Notices the pointer, looks toward it, and says hello when it comes close.
- Climbs both sides of the desktop, crosses the top edge, and climbs down.
- Finds suitable visible application windows, climbs their borders, walks
  across their top edge, and returns to the desktop.
- Reacts to clicks with a hop and can be picked up, dragged, and dropped.
- Keeps transparent window regions click-through so normal work stays usable.
- Offers speed, pause, window-exploration, startup, and quit controls from the
  macOS menu-bar item or Windows system-tray icon.
- Runs fully offline: no account, API, network connection, telemetry, or tokens.

### macOS extras

The macOS build adds a set of local awareness and utility features:

- **System watchdog** — warns about low battery, a pinned CPU, a filling disk,
  and network drops, reading IOKit, mach host statistics, volume capacity, and
  `NWPathMonitor`. Warnings use cooldowns so they never spam.
- **Work companion** — a focus timer (15/25/50 minutes plus a break), plus
  stretch nudges after a long unbroken stretch at the keyboard. Presence comes
  from the HID idle clock, so no accessibility permission is needed.
- **Quick actions** — region screenshot, in-memory clipboard history, pinned app
  launcher, dark-mode toggle, display sleep, screen lock, open Downloads, and a
  confirmed Empty Trash.
- **Memory** — Smokey keeps sessions, time awake, pets, naps, finished focus
  sessions, affection, and your habitual start hour in
  `~/Library/Application Support/Smokey/state.json`, and greets you accordingly.
  Clipboard contents are never written to disk.
- Smokey naps when you step away and gets livelier when you are working.

## Controls

| Action | Result |
|---|---|
| Click Smokey | Hop and react |
| Drag Smokey | Pick up and drop with gravity |
| Double-click Smokey | Open the quick-actions menu (macOS) |
| Right-click Smokey | Open the control menu |
| Tray/menu-bar item | Everything: status, focus timer, quick actions, behavior, diary, quit |

App-window exploration can be disabled while keeping screen-edge climbing.

## macOS

Requirements: macOS 12 or newer and the Xcode Command Line Tools.

```bash
chmod +x build.sh
./build.sh
open Smokey.app
```

The app is built as a menu-bar accessory with no Dock icon. The **Start Smokey
with macOS** toggle is available on macOS 13 and newer.

For a release-style build that runs on both Apple silicon and Intel Macs:

```bash
UNIVERSAL=1 VERSION=2.1.0 ./build.sh
```

Render the pose sheet without launching the app:

```bash
swiftc -swift-version 5 Cat.swift preview/main.swift -o preview_render
./preview_render
```

Render the README animation (needs `ffmpeg` for the last step):

```bash
swiftc -swift-version 5 -O Cat.swift preview/animation/main.swift -o animate_render
./animate_render frames
ffmpeg -framerate 18 -i frames/%03d.png \
  -vf "split[a][b];[a]palettegen=max_colors=64:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle" \
  -loop 0 preview/demo.gif
```

## Releasing

Push a version tag and the **Release** workflow builds both apps, attaches them
to a GitHub Release with checksums, and the download links at the top of this
page start pointing at it:

```bash
git tag v2.1.0 && git push origin v2.1.0
```

## Windows

Requirements for development: Windows 10/11 and the .NET 8 SDK.

```powershell
dotnet run --project .\windows\SmokeyPet.csproj
```

Create a single-file 64-bit build:

```powershell
dotnet publish .\windows\SmokeyPet.csproj -c Release -r win-x64 `
  --self-contained true -p:PublishSingleFile=true
```

The Windows app has no taskbar button. Use Smokey's cat-face icon in the system
tray for controls.

## Project layout

| Path | Purpose |
|---|---|
| `Cat.swift` | Cat artwork, animation, and roaming behavior |
| `main.swift`, `build.sh` | macOS app shell, windows, and menus |
| `Persistence.swift` | Saved state in Application Support |
| `SystemWatch.swift` | Battery, CPU, disk, and network monitoring |
| `WorkCompanion.swift` | Idle tracking, focus timer, break nudges |
| `QuickActions.swift` | Clipboard history and desktop chores |
| `Personality.swift` | Mood, memory, and dialogue selection |
| `preview/` | Pose-sheet renderer; `preview/animation/` renders the README GIF |
| `windows/` | Native Windows WPF app |
| `.github/workflows/build.yml` | macOS and Windows CI artifacts |
| `.github/workflows/release.yml` | Tagged releases with downloadable builds |

The two apps use native platform APIs and procedural/vector artwork. No external
runtime service or image asset pipeline is required.
