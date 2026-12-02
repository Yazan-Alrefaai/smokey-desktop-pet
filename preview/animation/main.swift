import Cocoa

// Renders the README's demo animation, frame by frame, with the app's own
// CatView drawing code: the same gait, tail spring, blink, ear twitch and
// squash the running app uses. Nothing here is hand-drawn. Not part of the
// shipped bundle.
//
//   swiftc -swift-version 5 Cat.swift preview/animation/main.swift -o animate_render
//   ./animate_render frames          # writes frames/000.png, 001.png, ...
//
// The motion is scripted rather than simulated (the real app moves a window
// around the screen, which has no meaning in a picture): he walks in, stops,
// blinks, twitches an ear, hops as if clicked, walks back and turns round,
// ending exactly where he started so the GIF loops without a jump.

let fps = 18.0
let stripW: CGFloat = 520
let stripH: CGFloat = 190
let supersample: CGFloat = 2
let outDir = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "frames"
try? FileManager.default.createDirectory(atPath: outDir, withIntermediateDirectories: true)

func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
    let u = min(1, max(0, (x - a) / (b - a)))
    return u * u * (3 - 2 * u)
}

// Left edge of the 220-point cat canvas, in strip coordinates, over time.
let leftX: Double = 10, rightX: Double = 290
let walkOut = (start: 0.4, end: 3.2)
let walkBack = (start: 5.0, end: 7.8)
let duration = 8.4

func position(_ t: Double) -> Double {
    if t < walkBack.start {
        return leftX + (rightX - leftX) * smooth(walkOut.start, walkOut.end, t)
    }
    return rightX - (rightX - leftX) * smooth(walkBack.start, walkBack.end, t)
}

/// A short pulse: sin over `length` seconds starting at `at`, else 0.
func pulse(_ t: Double, at: Double, length: Double, cycles: Double = 0.5) -> Double {
    let into = t - at
    guard into >= 0, into <= length else { return 0 }
    return sin(into / length * .pi * 2 * cycles)
}

let view = CatView(frame: NSRect(x: 0, y: 0, width: canvas, height: canvas))
view.settleTail()

let hopAt = 4.1
let frames = Int(duration * fps)
let dt = 1 / fps
var lastX = position(0)
var facing: CGFloat = 1

for frame in 0..<frames {
    let t = Double(frame) * dt
    let x = position(t)
    let speed = CGFloat((x - lastX) / dt)
    lastX = x

    // Turn to face the way he is going; at the very end, turn back round so
    // the last frame matches the first.
    if speed > 2 { facing = 1 } else if speed < -2 { facing = -1 }
    if t > walkBack.end + 0.25 { facing = 1 }

    view.t = t
    view.speed = speed
    view.targetSpeed = speed
    view.facing = facing
    view.mood = abs(speed) > 2 ? .walking : .idle
    view.stepPhase += Double(abs(speed)) * dt * 0.105        // same as advance(_:)

    // Tail: the app's damped spring, integrated in small steps.
    for _ in 0..<8 {
        let h = dt / 8
        let drive = Double(-speed) * 0.005 + sin(t * 1.3) * 0.10 + sin(view.stepPhase) * 0.04
        view.tailVel += ((drive - view.tailAngle) * 70 - view.tailVel * 7.5) * h
        view.tailAngle += view.tailVel * h
    }

    view.blinkAmount = max(pulse(t, at: 3.5, length: 0.15), pulse(t, at: 6.2, length: 0.15))
    view.earTwitch = pulse(t, at: 3.9, length: 0.22, cycles: 1)

    // Hop: squash on take-off, a startled face, and a little arc.
    if abs(t - hopAt) < dt / 2 {
        view.squash = 0.8
        view.surprise = 1
    }
    view.squash += (1.0 - view.squash) * min(1, dt * 12)
    view.surprise = max(0, view.surprise - dt * 2.2)
    let hopLength = 0.45
    let lift = (t > hopAt && t < hopAt + hopLength) ? sin((t - hopAt) / hopLength * .pi) * 16 : 0

    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                     pixelsWide: Int(stripW * supersample),
                                     pixelsHigh: Int(stripH * supersample),
                                     bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                     isPlanar: false, colorSpaceName: .deviceRGB,
                                     bytesPerRow: 0, bitsPerPixel: 0),
          let gctx = NSGraphicsContext(bitmapImageRep: rep) else {
        FileHandle.standardError.write(Data("could not create bitmap context\n".utf8))
        exit(1)
    }
    rep.size = NSSize(width: stripW, height: stripH)
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = gctx
    let ctx = gctx.cgContext
    ctx.scaleBy(x: supersample, y: supersample)

    // A plain desk: soft light gradient and a floor line, so the cat reads on
    // both GitHub's light and dark themes.
    let bg = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                        colors: [NSColor(calibratedRed: 0.95, green: 0.96, blue: 0.98, alpha: 1).cgColor,
                                 NSColor(calibratedRed: 0.88, green: 0.91, blue: 0.95, alpha: 1).cgColor] as CFArray,
                        locations: [0, 1])!
    ctx.drawLinearGradient(bg, start: CGPoint(x: 0, y: stripH), end: CGPoint(x: 0, y: 0), options: [])
    ctx.setFillColor(NSColor(calibratedRed: 0.80, green: 0.84, blue: 0.89, alpha: 1).cgColor)
    ctx.fill(CGRect(x: 0, y: 0, width: stripW, height: 22))

    ctx.saveGState()
    // The cat canvas is 220 tall and his paws sit low in it; shift it down so
    // he stands on the floor strip.
    ctx.translateBy(x: CGFloat(x), y: -22 + CGFloat(lift))
    view.draw(view.bounds)
    ctx.restoreGState()

    NSGraphicsContext.restoreGraphicsState()
    guard let png = rep.representation(using: .png, properties: [:]) else { exit(1) }
    try png.write(to: URL(fileURLWithPath: "\(outDir)/\(String(format: "%03d", frame)).png"))
}
print("wrote \(frames) frames to \(outDir)/ at \(Int(fps)) fps")
