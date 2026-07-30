# Smokey

A small, native macOS desktop cat inspired by the real Smokey.

![Smokey's walking and idle poses](preview.png)

He wanders along the bottom of the screen, pauses to breathe, blinks, twitches
his ears, swishes his fluffy white-tipped tail, and reacts when you pick him up.
His grey-and-white longhair coat is drawn entirely with Core Graphics.

**No network, no API, no tokens.** He is drawn procedurally with Core Graphics
and driven by a timer. Verified: the running process holds zero internet
sockets. He costs electricity and nothing else.

## Run

```bash
./build.sh && open Smokey.app
```

Double-click `Smokey.app` afterwards. No Dock icon and no menu bar — he's a
background ornament (`LSUIElement`).

Requires macOS 12 or later and the Xcode Command Line Tools (`xcode-select
--install`) to build.

## Interacting

| Action | Result |
|---|---|
| Click | small startled hop |
| Drag | pick him up; he falls and lands when released |
| Right-click | menu → **Quit Smokey** |

Only the cat is clickable; the rest of the window is click-through, so he never
gets between you and your work. He also never takes keyboard focus.

## Cost

~12% of one core, ~35 MB. Redrawing a transparent always-on-top window is the
floor here; most of the original cost was rebuilding fur outlines and
allocating colours every frame, which are now cached (see `Shapes`, `CC`,
`Grad` in `Cat.swift`). Runs at 30fps deliberately.

## Files

| File | |
|---|---|
| `Cat.swift` | procedural artwork, interactions, and animation |
| `main.swift` | window + app bootstrap |
| `preview/main.swift` | renders `preview.png`, a contact sheet of poses |
| `build.sh` | builds `Smokey.app` |

To check artwork changes without launching him:

```bash
mkdir -p .build/module-cache
swiftc -swift-version 5 -module-cache-path .build/module-cache \
  Cat.swift preview/main.swift -o preview_render && ./preview_render
```

## Starting him at login

Not configured. To do it yourself: System Settings → General → Login Items →
**+** → pick `Smokey.app`.

## License

MIT
