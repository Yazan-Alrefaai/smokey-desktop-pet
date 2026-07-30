import Cocoa

// Renders a contact sheet of poses so the artwork can be reviewed without
// running the app. Not part of the shipped bundle.

let cols = 4, rows = 2
let supersample: CGFloat = 3          // render at 3x so fine detail is legible

struct Pose {
    var stepPhase: Double = 0
    var speed: CGFloat = 34
    var facing: CGFloat = 1
    var blink: Double = 0
    var squash: Double = 1
    var t: Double = 0
    var surprise: Double = 0
}

// one full stride, then idle / mid-blink / squashed-and-startled / facing left
let poses: [Pose] = [
    Pose(stepPhase: 0.0),
    Pose(stepPhase: .pi / 2),
    Pose(stepPhase: .pi),
    Pose(stepPhase: 3 * .pi / 2),
    Pose(stepPhase: 0, speed: 0, t: 0.4),
    Pose(stepPhase: 0, speed: 0, blink: 1, t: 0.4),
    Pose(stepPhase: 0, speed: 0, squash: 0.82, t: 0.4, surprise: 1),
    Pose(stepPhase: .pi / 2, speed: -34, facing: -1),
]

let sheetW = CGFloat(cols) * canvas
let sheetH = CGFloat(rows) * canvas

guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                 pixelsWide: Int(sheetW * supersample),
                                 pixelsHigh: Int(sheetH * supersample),
                                 bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                 isPlanar: false, colorSpaceName: .deviceRGB,
                                 bytesPerRow: 0, bitsPerPixel: 0),
      let gctx = NSGraphicsContext(bitmapImageRep: rep) else {
    FileHandle.standardError.write(Data("could not create bitmap context\n".utf8))
    exit(1)
}
rep.size = NSSize(width: sheetW, height: sheetH)

NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = gctx
let ctx = gctx.cgContext
ctx.scaleBy(x: supersample, y: supersample)

// checkerboard, so anything that should be transparent is obvious
ctx.setFillColor(NSColor(white: 0.92, alpha: 1).cgColor)
ctx.fill(CGRect(x: 0, y: 0, width: sheetW, height: sheetH))
ctx.setFillColor(NSColor(white: 0.84, alpha: 1).cgColor)
for y in stride(from: CGFloat(0), to: sheetH, by: 14) {
    for x in stride(from: CGFloat(0), to: sheetW, by: 14) {
        if (Int(x / 14) + Int(y / 14)) % 2 == 0 {
            ctx.fill(CGRect(x: x, y: y, width: 14, height: 14))
        }
    }
}

for (i, pose) in poses.enumerated() {
    let view = CatView(frame: NSRect(x: 0, y: 0, width: canvas, height: canvas))
    view.stepPhase = pose.stepPhase
    view.speed = pose.speed
    view.targetSpeed = pose.speed
    view.facing = pose.facing
    view.blinkAmount = pose.blink
    view.squash = pose.squash
    view.t = pose.t
    view.surprise = pose.surprise
    view.settleTail()

    let col = CGFloat(i % cols)
    let row = CGFloat(rows - 1 - (i / cols))
    ctx.saveGState()
    ctx.translateBy(x: col * canvas, y: row * canvas)
    // clip to the cell, so anything drawn outside the window is visibly cut off
    // here exactly as it would be on screen
    ctx.clip(to: CGRect(x: 0, y: 0, width: canvas, height: canvas))
    view.draw(view.bounds)
    ctx.restoreGState()
}

NSGraphicsContext.restoreGraphicsState()

guard let png = rep.representation(using: .png, properties: [:]) else {
    FileHandle.standardError.write(Data("failed to encode png\n".utf8))
    exit(1)
}
let out = URL(fileURLWithPath: "preview.png")
try png.write(to: out)
print("wrote \(out.path)")
