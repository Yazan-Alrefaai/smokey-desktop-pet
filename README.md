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

## Controls

| Action | Result |
|---|---|
| Click Smokey | Hop and react |
| Drag Smokey | Pick up and drop with gravity |
| Right-click Smokey | Open the control menu |
| Tray/menu-bar item | Say hello, come here, pause, speed, startup, quit |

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
| `Cat.swift`, `main.swift`, `build.sh` | Native macOS app |
| `preview/` | macOS artwork preview renderer |
| `windows/` | Native Windows WPF app |
| `.github/workflows/build.yml` | macOS and Windows CI artifacts |

The two apps use native platform APIs and procedural/vector artwork. No external
runtime service or image asset pipeline is required.
