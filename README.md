# Smokey Desktop Pet

Smokey is a friendly grey-and-white desktop cat for **macOS and Windows**. Both
versions use the same rounded visual design, proportions, colors, personality,
and core behavior: walking, napping, pointer awareness, speech bubbles,
screen-edge climbing, app-window adventures, drag/drop physics, and local
controls.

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

Render the pose sheet without launching the app:

```bash
swiftc -swift-version 5 Cat.swift preview/main.swift -o preview_render
./preview_render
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
| `preview/` | macOS artwork preview renderer |
| `windows/` | Native Windows WPF app |
| `.github/workflows/build.yml` | macOS and Windows CI artifacts |

The two apps use native platform APIs and procedural/vector artwork. No external
runtime service or image asset pipeline is required.
