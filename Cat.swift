import Cocoa

// Smokey: a grey-and-white longhair who walks along the bottom of the screen.
// Everything is drawn procedurally — no image assets, no network, no model calls.

// MARK: - Geometry (view space, origin bottom-left, cat faces right)

// These dimensions and local coordinates mirror the Windows WPF renderer.
// Keeping one 220-point canvas and the same silhouette on both platforms makes
// Smokey look like the same character instead of two platform-specific cats.
let canvas: CGFloat = 220

/// Something Smokey wants to say. Urgent remarks jump the queue, linger longer,
/// and wake him up.
struct SmokeyRemark {
    var text: String
    var duration: TimeInterval = 3.4
    var urgent = false
}

private let pawY: CGFloat = 45
private let petCenterX: CGFloat = 110
private let petCenterY: CGFloat = 90
private let headCX: CGFloat = 47
private let headCY: CGFloat = 23
private let headR: CGFloat = 22
private let tailRoot = CGPoint(x: -42, y: 3)

// MARK: - Palette (sampled from Smokey)

private let furGrey       = NSColor(srgbRed: 112 / 255, green: 116 / 255, blue: 130 / 255, alpha: 1)
private let furGreyDark   = NSColor(srgbRed: 73 / 255, green: 77 / 255, blue: 91 / 255, alpha: 1)
private let furGreyLight  = NSColor(srgbRed: 160 / 255, green: 165 / 255, blue: 177 / 255, alpha: 1)
private let furWhite      = NSColor(srgbRed: 246 / 255, green: 244 / 255, blue: 239 / 255, alpha: 1)
private let furWhiteShade = NSColor(srgbRed: 221 / 255, green: 218 / 255, blue: 211 / 255, alpha: 1)
private let nosePink      = NSColor(srgbRed: 229 / 255, green: 157 / 255, blue: 164 / 255, alpha: 1)
private let earPink       = NSColor(srgbRed: 208 / 255, green: 148 / 255, blue: 155 / 255, alpha: 1)
private let eyeGold       = NSColor(srgbRed: 174 / 255, green: 183 / 255, blue: 95 / 255, alpha: 1)
private let eyeGoldDeep   = NSColor(srgbRed: 118 / 255, green: 132 / 255, blue: 52 / 255, alpha: 1)
private let ink           = NSColor(srgbRed: 35 / 255, green: 32 / 255, blue: 33 / 255, alpha: 1)

// MARK: - Path helpers

private func midpoint(_ a: CGPoint, _ b: CGPoint) -> CGPoint {
    CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2)
}

/// A closed curve threaded smoothly through `pts`.
private func smoothClosedPath(_ pts: [CGPoint]) -> CGPath {
    let p = CGMutablePath()
    guard pts.count > 2 else { return p }
    p.move(to: midpoint(pts[pts.count - 1], pts[0]))
    for i in 0..<pts.count {
        let cur = pts[i]
        p.addQuadCurve(to: midpoint(cur, pts[(i + 1) % pts.count]), control: cur)
    }
    p.closeSubpath()
    return p
}

/// Walks a closed polyline and returns `count` points spaced evenly along it.
private func resampleClosed(_ pts: [CGPoint], count: Int) -> [CGPoint] {
    var seg: [(CGPoint, CGPoint, CGFloat)] = []
    var total: CGFloat = 0
    for i in 0..<pts.count {
        let a = pts[i], b = pts[(i + 1) % pts.count]
        let d = hypot(b.x - a.x, b.y - a.y)
        seg.append((a, b, d))
        total += d
    }
    guard total > 0 else { return pts }

    var out: [CGPoint] = []
    out.reserveCapacity(count)
    var si = 0
    var walked: CGFloat = 0
    for i in 0..<count {
        let target = CGFloat(i) / CGFloat(count) * total
        while si < seg.count - 1 && walked + seg[si].2 < target {
            walked += seg[si].2
            si += 1
        }
        let (a, b, d) = seg[si]
        let f = d > 0 ? (target - walked) / d : 0
        out.append(CGPoint(x: a.x + (b.x - a.x) * f, y: a.y + (b.y - a.y) * f))
    }
    return out
}

/// Pushes each point of a closed outline out along its own normal by a sine
/// wave. Applied to any silhouette, this reads as long fur.
private func furred(_ outline: [CGPoint], bumps: CGFloat, amp: CGFloat,
                    phase: CGFloat = 0, samples: Int = 96) -> CGPath {
    let pts = resampleClosed(outline, count: samples)
    var cx: CGFloat = 0, cy: CGFloat = 0
    for p in pts { cx += p.x; cy += p.y }
    cx /= CGFloat(pts.count); cy /= CGFloat(pts.count)

    var out: [CGPoint] = []
    out.reserveCapacity(pts.count)
    for i in 0..<pts.count {
        let prev = pts[(i - 1 + pts.count) % pts.count]
        let next = pts[(i + 1) % pts.count]
        var nx = next.y - prev.y
        var ny = -(next.x - prev.x)
        let len = hypot(nx, ny)
        if len > 0 { nx /= len; ny /= len }
        // make sure the normal points away from the centre
        if nx * (pts[i].x - cx) + ny * (pts[i].y - cy) < 0 { nx = -nx; ny = -ny }
        let d = sin(CGFloat(i) / CGFloat(pts.count) * .pi * 2 * bumps + phase) * amp
        out.append(CGPoint(x: pts[i].x + nx * d, y: pts[i].y + ny * d))
    }
    return smoothClosedPath(out)
}

/// Convenience: a furred ellipse, for the head and the softer white patches.
private func furredOval(cx: CGFloat, cy: CGFloat, rx: CGFloat, ry: CGFloat,
                        bumps: CGFloat, amp: CGFloat, phase: CGFloat = 0) -> CGPath {
    var pts: [CGPoint] = []
    for i in 0..<48 {
        let th = CGFloat(i) / 48 * .pi * 2
        pts.append(CGPoint(x: cx + cos(th) * rx, y: cy + sin(th) * ry))
    }
    return furred(pts, bumps: bumps, amp: amp, phase: phase, samples: 96)
}

private func cubicPoint(_ t: CGFloat, _ p0: CGPoint, _ p1: CGPoint,
                        _ p2: CGPoint, _ p3: CGPoint) -> CGPoint {
    let u = 1 - t
    let a = u * u * u, b = 3 * u * u * t, c = 3 * u * t * t, d = t * t * t
    return CGPoint(x: a * p0.x + b * p1.x + c * p2.x + d * p3.x,
                   y: a * p0.y + b * p1.y + c * p2.y + d * p3.y)
}

private func rotated(_ p: CGPoint, around o: CGPoint, by a: CGFloat) -> CGPoint {
    let dx = p.x - o.x, dy = p.y - o.y
    return CGPoint(x: o.x + dx * cos(a) - dy * sin(a),
                   y: o.y + dx * sin(a) + dy * cos(a))
}

// MARK: - Cached colours and gradients

/// `NSColor.cgColor` and `CGGradient.init` both allocate, and at 60fps across
/// dozens of fills per frame that allocation dominated the profile. Every colour
/// and gradient that doesn't depend on animation state is built once.
private enum CC {
    static let grey        = furGrey.cgColor
    static let greyDark    = furGreyDark.cgColor
    static let greyLight   = furGreyLight.cgColor
    static let white       = furWhite.cgColor
    static let whiteShade  = furWhiteShade.cgColor
    static let nose        = nosePink.cgColor
    static let inkFill     = ink.cgColor

    // far-side limbs are drawn dimmed
    static let greyFar       = furGrey.withAlphaComponent(0.68).cgColor
    static let whiteFar      = furWhite.withAlphaComponent(0.68).cgColor
    static let pawEdgeNear   = furWhiteShade.withAlphaComponent(0.9).cgColor
    static let pawEdgeFar    = furWhiteShade.withAlphaComponent(0.61).cgColor
    static let legEdgeNear   = furWhiteShade.withAlphaComponent(0.6).cgColor
    static let legEdgeFar    = furWhiteShade.withAlphaComponent(0.41).cgColor

    static let earInner      = earPink.withAlphaComponent(0.8).cgColor
    static let earTuft       = furWhite.withAlphaComponent(0.75).cgColor
    static let tailWispWhite = furWhite.withAlphaComponent(0.5).cgColor
    static let tailWispGrey  = furGreyLight.withAlphaComponent(0.5).cgColor
    static let eyeEdge       = furGreyDark.withAlphaComponent(0.7).cgColor
    static let catchlight    = NSColor(white: 1, alpha: 0.9).cgColor
    static let mouth         = furGreyDark.cgColor
    static let whisker       = NSColor(white: 1, alpha: 220 / 255).cgColor
    static let softOutline   = NSColor(srgbRed: 53 / 255, green: 55 / 255,
                                       blue: 67 / 255, alpha: 88 / 255).cgColor
}

private enum Grad {
    private static let rgb = CGColorSpaceCreateDeviceRGB()

    static let body = CGGradient(colorsSpace: rgb,
                                 colors: [CC.greyLight, CC.grey, CC.greyDark] as CFArray,
                                 locations: [0, 0.52, 1])!
    static let head = CGGradient(colorsSpace: rgb,
                                 colors: [CC.greyLight, CC.grey] as CFArray,
                                 locations: [0, 1])!
    static let whiteWash = CGGradient(colorsSpace: rgb,
                                      colors: [furWhite.withAlphaComponent(1).cgColor,
                                               furWhite.withAlphaComponent(1).cgColor,
                                               furWhite.withAlphaComponent(0).cgColor] as CFArray,
                                      locations: [0, 0.4, 1])!
    static let haunch = CGGradient(colorsSpace: rgb,
                                   colors: [furGreyDark.withAlphaComponent(0.30).cgColor,
                                            furGreyDark.withAlphaComponent(0).cgColor] as CFArray,
                                   locations: [0, 1])!
    static let eye = CGGradient(colorsSpace: rgb,
                                colors: [eyeGold.cgColor, eyeGoldDeep.cgColor] as CFArray,
                                locations: [0, 1])!
}

// MARK: - Cached shapes

/// Building a furred outline means resampling and offsetting ~96 points, which
/// is far too much to redo 60 times a second. None of these shapes change between
/// frames — only the transform above them does — so they are built once.
private enum Shapes {
    // Retained for the legacy drawing helpers below; the active renderer uses
    // the matching Windows ellipses and paths in drawWindowsHead.
    static let ruff = CGPath(ellipseIn: CGRect(x: 20, y: -9, width: 36, height: 34),
                             transform: nil)
    static let head = CGPath(ellipseIn: CGRect(x: 23, y: 1, width: 48, height: 44),
                             transform: nil)

    static let body: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -51, y: -8))
        p.addCurve(to: CGPoint(x: -26, y: 28),
                   control1: CGPoint(x: -52, y: 9),
                   control2: CGPoint(x: -42, y: 25))
        p.addCurve(to: CGPoint(x: 14, y: 27),
                   control1: CGPoint(x: -10, y: 31),
                   control2: CGPoint(x: 2, y: 24))
        p.addCurve(to: CGPoint(x: 43, y: 4),
                   control1: CGPoint(x: 29, y: 29),
                   control2: CGPoint(x: 41, y: 18))
        p.addCurve(to: CGPoint(x: 16, y: -28),
                   control1: CGPoint(x: 47, y: -11),
                   control2: CGPoint(x: 34, y: -26))
        p.addCurve(to: CGPoint(x: -51, y: -8),
                   control1: CGPoint(x: -5, y: -31),
                   control2: CGPoint(x: -39, y: -28))
        p.closeSubpath()
        return p
    }()

    static let chest: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 21, y: 21))
        p.addCurve(to: CGPoint(x: 39, y: -10),
                   control1: CGPoint(x: 36, y: 18),
                   control2: CGPoint(x: 43, y: 6))
        p.addCurve(to: CGPoint(x: 10, y: -27),
                   control1: CGPoint(x: 36, y: -24),
                   control2: CGPoint(x: 24, y: -29))
        p.addCurve(to: CGPoint(x: 17, y: 2),
                   control1: CGPoint(x: 20, y: -18),
                   control2: CGPoint(x: 17, y: -7))
        p.addCurve(to: CGPoint(x: 21, y: 21),
                   control1: CGPoint(x: 17, y: 10),
                   control2: CGPoint(x: 17, y: 16))
        p.closeSubpath()
        return p
    }()

    static let muzzle: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 34, y: 17))
        p.addCurve(to: CGPoint(x: 48, y: 4),
                   control1: CGPoint(x: 35, y: 8),
                   control2: CGPoint(x: 40, y: 2))
        p.addCurve(to: CGPoint(x: 64, y: 16),
                   control1: CGPoint(x: 54, y: 2),
                   control2: CGPoint(x: 64, y: 8))
        p.addCurve(to: CGPoint(x: 49, y: 15),
                   control1: CGPoint(x: 60, y: 13),
                   control2: CGPoint(x: 55, y: 14))
        p.addCurve(to: CGPoint(x: 34, y: 17),
                   control1: CGPoint(x: 43, y: 13),
                   control2: CGPoint(x: 38, y: 13))
        p.closeSubpath()
        return p
    }()

    static let blaze: CGPath = {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: 43, y: 44))
        p.addCurve(to: CGPoint(x: 51, y: 29),
                   control1: CGPoint(x: 47, y: 39),
                   control2: CGPoint(x: 51, y: 36))
        p.addCurve(to: CGPoint(x: 45, y: 18),
                   control1: CGPoint(x: 51, y: 24),
                   control2: CGPoint(x: 48, y: 20))
        p.addCurve(to: CGPoint(x: 40, y: 36),
                   control1: CGPoint(x: 42, y: 25),
                   control2: CGPoint(x: 39, y: 30))
        p.addCurve(to: CGPoint(x: 43, y: 44),
                   control1: CGPoint(x: 40, y: 39),
                   control2: CGPoint(x: 41, y: 42))
        p.closeSubpath()
        return p
    }()
}

// MARK: - Behavior

enum Mood {
    case walking
    case idle
    case sleeping
    case held
    case falling
    case seekingWindow
    case windowClimbUp
    case windowTop
    case windowClimbDown
    case screenClimbUp
    case ceiling
    case screenClimbDown
}

// MARK: - View

final class CatView: NSView {

    // Animation state is internal rather than private so the preview harness
    // can pose the cat directly without running the simulation.
    var t: Double = 0
    var stepPhase: Double = 0

    var mood: Mood = .idle {
        didSet {
            guard mood != oldValue else { return }
            stateAge = 0
            stalledFor = 0
            previousOrigin = nil
            sinceSurfaceCheck = 0
        }
    }
    var moodTimer: Double = 1.0
    var facing: CGFloat = 1              // +1 right, -1 left
    var speed: CGFloat = 0               // points/sec, signed
    var targetSpeed: CGFloat = 0
    var vy: CGFloat = 0                  // only non-zero while falling

    var blinkTimer: Double = 2.0
    var blinkAmount: Double = 0          // 0 open, 1 shut

    var earTimer: Double = 3.0
    var earTwitch: Double = 0

    var tailAngle: Double = 0            // damped spring, lags the body
    var tailVel: Double = 0

    var squash: Double = 1.0             // 1.0 = neutral
    var surprise: Double = 0
    var rotation: CGFloat = 0
    var eyeLook: CGFloat = 0

    var paused = false
    var exploresWindows = true
    var paceMultiplier: CGFloat = 1
    /// Set while the user is away from the machine.
    var drowsy = false
    /// Set while the user is deep in a working stretch: Smokey stays on the
    /// floor and off their windows.
    var calmMode = false
    var speechHandler: ((String, TimeInterval) -> Void)?
    var contextMenuHandler: ((NSEvent) -> Void)?
    var doubleClickHandler: ((NSEvent) -> Void)?
    /// Called on a plain click so the personality layer can pick the line.
    var petHandler: (() -> Void)?
    var napHandler: (() -> Void)?
    /// When true the ambient chatter is driven from outside instead of the
    /// built-in random timer.
    var externalChatter = false

    private var dragOffset: NSPoint = .zero
    private var dragging = false
    private var pressPoint: NSPoint = .zero
    private var greetingTimer: Double = 0.9
    private var randomSpeechTimer: Double = 20
    private var pointerGreetingCooldown: Double = 0
    private var screenWallIsLeft = false
    private var adventureRect: CGRect?
    private var adventureWindowID: CGWindowID?
    private var adventureStartsLeft = false
    private var fallLandingY: CGFloat?
    private var fallLandingSurface: CGRect?
    private var fallLandingWindowID: CGWindowID?

    /// Watchdog state. Any airborne pose that stops making progress — because
    /// the window it was aiming at moved, closed, or was never reachable — gets
    /// dropped back to the floor instead of freezing there.
    private var stateAge: Double = 0
    private var stalledFor: Double = 0
    private var previousOrigin: CGPoint?
    /// Pinned for the duration of a climb so a window straddling two displays
    /// cannot swap the geometry mid-move.
    private var lockedScreen: NSScreen?
    private var sinceSurfaceCheck: Double = 0

    override var isFlipped: Bool { false }

    override func hitTest(_ point: NSPoint) -> NSView? {
        // Only the cat is clickable. The rest of the window is click-through,
        // so it never gets between the user and their actual work.
        let p = convert(point, from: superview)
        let box = NSRect(x: 22, y: pawY - 10, width: canvas - 44, height: 125)
        return box.contains(p) ? self : nil
    }

    // MARK: Simulation

    func advance(_ dt: Double) {
        t += dt

        updateSpeechTimers(dt)
        updatePointerAwareness(dt)

        if !paused && (mood == .walking || mood == .idle || mood == .sleeping) {
            moodTimer -= dt
            if moodTimer <= 0 { pickNewMood() }
        }

        let accel: CGFloat = 80
        let desiredSpeed = paused ? CGFloat.zero : targetSpeed
        if speed < desiredSpeed { speed = min(desiredSpeed, speed + accel * dt) }
        if speed > desiredSpeed { speed = max(desiredSpeed, speed - accel * dt) }
        if abs(speed) > 1 { facing = speed > 0 ? 1 : -1 }

        // The gait advances with distance covered, not with time, so the paws
        // stay planted when he slows to a stop.
        stepPhase += Double(abs(speed)) * dt * 0.105

        if !paused { moveWindow(dt) }
        updateBlink(dt)
        updateEars(dt)
        updateTail(dt)

        squash += (1.0 - squash) * min(1, dt * 12)
        surprise = max(0, surprise - dt * 2.2)

        needsDisplay = true
    }

    private func pickNewMood() {
        guard let screen = window?.screen ?? NSScreen.main else { return }
        if mood == .walking {
            mood = .idle
            targetSpeed = 0
            moodTimer = Double.random(in: 1.5...4.5)
        } else if mood == .sleeping {
            mood = .idle
            targetSpeed = 0
            moodTimer = Double.random(in: 0.7...1.8)
        } else {
            if exploresWindows && !calmMode && Double.random(in: 0...1) < 0.26,
               tryBeginWindowAdventure(on: screen) {
                return
            }
            // A drowsy cat naps far more often and for much longer.
            if Double.random(in: 0...1) < (drowsy ? 0.75 : 0.15) {
                mood = .sleeping
                targetSpeed = 0
                moodTimer = drowsy ? Double.random(in: 20...45)
                                   : Double.random(in: 4.0...9.0)
                napHandler?()
                return
            }

            mood = .walking
            let pace = CGFloat.random(in: 22...42) * paceMultiplier
            let x = window?.frame.midX ?? screen.frame.midX
            let margin: CGFloat = 100
            if x < screen.visibleFrame.minX + margin {
                targetSpeed = pace
            } else if x > screen.visibleFrame.maxX - margin {
                targetSpeed = -pace
            } else {
                targetSpeed = Bool.random() ? pace : -pace
            }
            moodTimer = Double.random(in: 3.0...8.0)
        }
    }

    private func moveWindow(_ dt: Double) {
        guard let win = window else { return }
        // While airborne the screen is pinned: a cat halfway up a window edge
        // must not have the geometry swapped out from under it.
        let screen: NSScreen
        if isAirborne, let locked = lockedScreen {
            screen = locked
        } else {
            guard let current = win.screen ?? NSScreen.main else { return }
            screen = current
            lockedScreen = isAirborne ? current : nil
        }

        if isAirborne { revalidateSurface(dt) }

        let bounds = screen.visibleFrame
        let ground = bounds.minY - pawY + 4      // window origin that puts paws on the floor
        let ceiling = bounds.maxY - (canvas - pawY)
        var origin = win.frame.origin

        switch mood {
        case .falling:
            vy -= 1400 * dt
            origin.y += vy * dt
            let landing = fallLandingY ?? ground
            if origin.y <= landing {
                origin.y = landing
                squash = 1.0 - min(0.30, Double(-vy) / 2800)
                vy = 0
                rotation = 0
                if let surface = fallLandingSurface {
                    adventureRect = surface
                    adventureWindowID = fallLandingWindowID
                    mood = .windowTop
                    facing = Bool.random() ? 1 : -1
                    speed = facing * 28 * paceMultiplier
                    targetSpeed = speed
                    moodTimer = Double.random(in: 2...5)
                    speak("Soft landing.", for: 1.6)
                } else {
                    adventureRect = nil
                    adventureWindowID = nil
                    lockedScreen = nil
                    mood = .idle
                    targetSpeed = 0
                    moodTimer = Double.random(in: 0.5...1.2)
                }
                fallLandingY = nil
                fallLandingSurface = nil
                fallLandingWindowID = nil
            }

        case .seekingWindow:
            guard let surface = adventureRect else {
                returnToFloor(on: screen)
                break
            }
            let edge = adventureStartsLeft ? surface.minX : surface.maxX
            let contactOffset = canvas / 2 - pawY
            let desiredCenter = edge + (adventureStartsLeft ? contactOffset : -contactOffset)
            let direction: CGFloat = desiredCenter >= origin.x + canvas / 2 ? 1 : -1
            targetSpeed = direction * 48 * paceMultiplier
            origin.x += speed * dt
            origin.y = ground
            let remaining = desiredCenter - (origin.x + canvas / 2)
            if abs(remaining) < 4 || (remaining > 0 ? CGFloat(1) : -1) != direction {
                mood = .windowClimbUp
                applyWallPose(to: &origin, edge: edge,
                              leftWall: adventureStartsLeft, goingUp: true)
                speed = 48 * paceMultiplier
                targetSpeed = speed
                speak("Up I go!", for: 1.7)
            }

        case .windowClimbUp:
            guard let surface = adventureRect else {
                prepareFallLanding()
                mood = .falling
                break
            }
            let edge = adventureStartsLeft ? surface.minX : surface.maxX
            applyWallPose(to: &origin, edge: edge,
                          leftWall: adventureStartsLeft, goingUp: true)
            origin.y += 52 * paceMultiplier * dt
            let top = surface.maxY - pawY
            if origin.y >= top {
                origin.y = top
                rotation = 0
                mood = .windowTop
                facing = adventureStartsLeft ? 1 : -1
                speed = facing * 34 * paceMultiplier
                targetSpeed = speed
                let edgeInset = canvas / 2 - pawY
                origin.x = (adventureStartsLeft
                    ? surface.minX + edgeInset
                    : surface.maxX - edgeInset) - canvas / 2
                moodTimer = Double.random(in: 3...6)
            }

        case .windowTop:
            guard let surface = adventureRect else {
                prepareFallLanding()
                mood = .falling
                break
            }
            rotation = 0
            origin.y = surface.maxY - pawY
            targetSpeed = facing * 34 * paceMultiplier
            origin.x += speed * dt
            moodTimer -= dt
            let center = origin.x + canvas / 2
            let edgeInset = canvas / 2 - pawY - 4
            let reachedEdge = facing > 0
                ? center >= surface.maxX - edgeInset
                : center <= surface.minX + edgeInset
            if reachedEdge || moodTimer <= 0 {
                adventureStartsLeft = facing < 0
                let edge = adventureStartsLeft ? surface.minX : surface.maxX
                mood = .windowClimbDown
                applyWallPose(to: &origin, edge: edge,
                              leftWall: adventureStartsLeft, goingUp: false)
                speak("Coming down.", for: 1.6)
            }

        case .windowClimbDown:
            let edge = adventureStartsLeft
                ? (adventureRect?.minX ?? bounds.minX)
                : (adventureRect?.maxX ?? bounds.maxX)
            applyWallPose(to: &origin, edge: edge,
                          leftWall: adventureStartsLeft, goingUp: false)
            origin.y -= 55 * paceMultiplier * dt
            if origin.y <= ground {
                origin.y = ground
                rotation = 0
                adventureRect = nil
                adventureWindowID = nil
                lockedScreen = nil
                mood = .idle
                speed = 0
                targetSpeed = 0
                facing = Bool.random() ? 1 : -1
                moodTimer = Double.random(in: 0.7...2.7)
                speak("Made it!", for: 1.5)
            }

        case .screenClimbUp:
            let edge = screenWallIsLeft ? bounds.minX : bounds.maxX
            applyWallPose(to: &origin, edge: edge,
                          leftWall: screenWallIsLeft, goingUp: true)
            origin.y += 55 * paceMultiplier * dt
            if origin.y >= ceiling {
                origin.y = ceiling
                mood = .ceiling
                rotation = .pi
                facing = screenWallIsLeft ? -1 : 1
                speed = (screenWallIsLeft ? 1 : -1) * 42 * paceMultiplier
                targetSpeed = speed
                speak("New route!", for: 1.7)
            }

        case .ceiling:
            rotation = .pi
            origin.y = ceiling
            targetSpeed = (screenWallIsLeft ? 1 : -1) * 42 * paceMultiplier
            origin.x += speed * dt
            let destination = screenWallIsLeft ? bounds.maxX : bounds.minX
            let center = origin.x + canvas / 2
            let arrived = screenWallIsLeft ? center >= destination : center <= destination
            if arrived {
                screenWallIsLeft.toggle()
                mood = .screenClimbDown
                applyWallPose(to: &origin, edge: destination,
                              leftWall: screenWallIsLeft, goingUp: false)
                speed = 50 * paceMultiplier
                targetSpeed = speed
            }

        case .screenClimbDown:
            let edge = screenWallIsLeft ? bounds.minX : bounds.maxX
            applyWallPose(to: &origin, edge: edge,
                          leftWall: screenWallIsLeft, goingUp: false)
            origin.y -= 58 * paceMultiplier * dt
            if origin.y <= ground {
                origin.y = ground
                rotation = 0
                mood = .idle
                facing = screenWallIsLeft ? 1 : -1
                speed = 0
                targetSpeed = 0
                moodTimer = Double.random(in: 0.8...2.8)
                speak("Hi again!", for: 1.7)
            }

        case .walking, .idle, .sleeping:
            origin.x += speed * dt
            origin.y = ground

            if mood == .walking {
                let center = origin.x + canvas / 2
                let hitLeft = center <= bounds.minX
                let hitRight = center >= bounds.maxX
                if hitLeft || hitRight {
                    if Double.random(in: 0...1) < 0.68 {
                        screenWallIsLeft = hitLeft
                        mood = .screenClimbUp
                        applyWallPose(to: &origin,
                                      edge: hitLeft ? bounds.minX : bounds.maxX,
                                      leftWall: hitLeft, goingUp: true)
                        speed = 50 * paceMultiplier
                        targetSpeed = speed
                        speak(Bool.random() ? "Climb time!" : "Going up!", for: 1.7)
                    } else if hitLeft {
                        speed = abs(speed)
                        targetSpeed = abs(targetSpeed)
                        facing = 1
                    } else {
                        speed = -abs(speed)
                        targetSpeed = -abs(targetSpeed)
                        facing = -1
                    }
                }
            }

        case .held:
            break
        }

        // Skip the move when he hasn't actually gone anywhere. A standing cat
        // then costs no window-server recompositing at all.
        let cur = win.frame.origin
        if abs(cur.x - origin.x) > 0.05 || abs(cur.y - origin.y) > 0.05 {
            win.setFrameOrigin(origin)
        }

        watchProgress(dt, at: origin, ground: ground)
    }

    /// True whenever Smokey is anywhere other than the desktop floor.
    private var isAirborne: Bool {
        switch mood {
        case .walking, .idle, .sleeping, .held: return false
        default: return true
        }
    }

    /// Notices when a climb has quietly stopped working and bails out.
    private func watchProgress(_ dt: Double, at origin: CGPoint, ground: CGFloat) {
        guard isAirborne, mood != .falling else {
            stalledFor = 0
            previousOrigin = origin
            return
        }

        stateAge += dt
        if let previous = previousOrigin,
           hypot(origin.x - previous.x, origin.y - previous.y) < 0.4 {
            stalledFor += dt
        } else {
            stalledFor = 0
        }
        previousOrigin = origin

        // Three seconds without moving, or a minute in one pose, means the
        // target is gone or was never reachable.
        if stalledFor > 3 || stateAge > 60 {
            bailToFloor(reason: stalledFor > 3 ? "Stuck! Jumping down."
                                               : "Enough climbing.")
        }
    }

    private func bailToFloor(reason: String) {
        adventureRect = nil
        adventureWindowID = nil
        lockedScreen = nil
        rotation = 0
        speed = 0
        targetSpeed = 0
        prepareFallLanding()
        mood = .falling
        vy = 0
        speak(reason, for: 1.8)
    }

    /// Keeps the stored rect in step with the real window: Smokey rides along
    /// when it is dragged, and gets off when it closes or is resized away.
    private func revalidateSurface(_ dt: Double) {
        guard adventureWindowID != nil, let known = adventureRect else { return }
        sinceSurfaceCheck += dt
        guard sinceSurfaceCheck >= 0.5 else { return }
        sinceSurfaceCheck = 0

        guard let live = liveAdventureRect() else {
            bailToFloor(reason: "It vanished!")
            return
        }
        guard live != known else { return }

        adventureRect = live
        // Standing on the top edge, follow the window sideways so he stays put
        // relative to whatever he is sitting on.
        if mood == .windowTop, let win = window {
            let dx = live.midX - known.midX
            if abs(dx) > 0.5 {
                win.setFrameOrigin(NSPoint(x: win.frame.origin.x + dx,
                                           y: win.frame.origin.y))
                previousOrigin = nil
            }
        }
    }

    private func applyWallPose(to origin: inout CGPoint, edge: CGFloat,
                               leftWall: Bool, goingUp: Bool) {
        let contactOffset = canvas / 2 - pawY
        if leftWall {
            rotation = -.pi / 2
            facing = goingUp ? -1 : 1
            origin.x = edge + contactOffset - canvas / 2
        } else {
            rotation = .pi / 2
            facing = goingUp ? 1 : -1
            origin.x = edge - contactOffset - canvas / 2
        }
    }

    private func returnToFloor(on screen: NSScreen) {
        adventureRect = nil
        adventureWindowID = nil
        lockedScreen = nil
        rotation = 0
        mood = .walking
        let direction: CGFloat = Bool.random() ? 1 : -1
        targetSpeed = direction * 34 * paceMultiplier
        facing = direction
        moodTimer = Double.random(in: 2...5)
        let ground = screen.visibleFrame.minY - pawY + 4
        if let win = window, win.frame.minY > ground + 2 {
            prepareFallLanding()
            mood = .falling
        }
    }

    private func updateSpeechTimers(_ dt: Double) {
        if greetingTimer > 0 {
            greetingTimer -= dt
            if greetingTimer <= 0 {
                speak("Hi! I'm Smokey.", for: 2.8)
                pointerGreetingCooldown = 12
            }
        }

        guard !externalChatter else { return }
        randomSpeechTimer -= dt
        if randomSpeechTimer <= 0 {
            if mood == .idle || mood == .walking || mood == .windowTop {
                let thoughts = [
                    "Hi!", "Mrrp?", "I'm exploring.", "Nice window!",
                    "Tiny break?", "You're doing great.", "What are we making?",
                    "I found an edge!"
                ]
                speak(thoughts.randomElement()!, for: 2.3)
            }
            randomSpeechTimer = Double.random(in: 28...63)
        }
    }

    private func updatePointerAwareness(_ dt: Double) {
        pointerGreetingCooldown = max(0, pointerGreetingCooldown - dt)
        guard let frame = window?.frame else { return }

        let mouse = NSEvent.mouseLocation
        let dx = mouse.x - frame.midX
        let dy = mouse.y - frame.midY
        let distance = hypot(dx, dy)
        eyeLook = max(-1, min(1, dx / 85))

        if distance < 60 {
            surprise = max(surprise, 0.7)
            if mood == .sleeping {
                mood = .idle
                moodTimer = 1
                speak("Oh! Hi.", for: 1.8)
            }
        }

        if distance < 150 && pointerGreetingCooldown <= 0 &&
           (mood == .idle || mood == .walking) {
            speak(Bool.random() ? "Hi!" : "Hello there!", for: 2)
            pointerGreetingCooldown = 32
        }
    }

    private func speak(_ text: String, for duration: TimeInterval) {
        speechHandler?(text, duration)
    }

    private func tryBeginWindowAdventure(on screen: NSScreen) -> Bool {
        let currentX = window?.frame.midX ?? screen.frame.midX
        let floor = screen.visibleFrame.minY
        let candidates: [(surface: WindowSurface, startsLeft: Bool, distance: CGFloat)] =
            windowSurfaces(on: screen).compactMap { surface in
                let rect = surface.rect
                guard rect.minY <= floor + 90,
                      rect.maxY > floor + 150,
                      rect.maxY < screen.visibleFrame.maxY - 100 else {
                    return nil
                }
                let leftDistance = abs(currentX - rect.minX)
                let rightDistance = abs(currentX - rect.maxX)
                return (surface, leftDistance <= rightDistance,
                        min(leftDistance, rightDistance))
            }.sorted { $0.distance < $1.distance }

        guard let choice = Array(candidates.prefix(4)).randomElement() else {
            return false
        }

        adventureRect = choice.surface.rect
        adventureWindowID = choice.surface.id
        adventureStartsLeft = choice.startsLeft
        mood = .seekingWindow
        moodTimer = 20
        speak("Let's explore!", for: 1.8)
        return true
    }

    /// A climbable window, kept with its id so the live rect can be re-read
    /// while Smokey is standing on it.
    struct WindowSurface {
        var id: CGWindowID
        var rect: CGRect
    }

    /// Re-reads the rect of the window Smokey is currently attached to.
    /// Returns nil once that window is closed, hidden, or no longer usable.
    private func liveAdventureRect() -> CGRect? {
        guard let id = adventureWindowID,
              let screen = lockedScreen ?? window?.screen ?? NSScreen.main
        else { return nil }
        return windowSurfaces(on: screen, ignoringFrontmost: false)
            .first { $0.id == id }?.rect
    }

    private func windowSurfaces(on screen: NSScreen,
                                ignoringFrontmost: Bool = true) -> [WindowSurface] {
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let raw = CGWindowListCopyWindowInfo(options, kCGNullWindowID)
                as? [[String: Any]] else {
            return []
        }

        let desktopTop = NSScreen.screens.map { $0.frame.maxY }.max()
            ?? screen.frame.maxY
        let ownPID = ProcessInfo.processInfo.processIdentifier
        // Leave the window the user is actually typing in alone.
        let frontPID = ignoringFrontmost
            ? NSWorkspace.shared.frontmostApplication?.processIdentifier
            : nil
        let visible = screen.visibleFrame

        return raw.compactMap { info in
            guard (info[kCGWindowLayer as String] as? Int) == 0,
                  let ownerPID = info[kCGWindowOwnerPID as String] as? Int,
                  ownerPID != Int(ownPID),
                  ownerPID != frontPID.map({ Int($0) }),
                  let owner = info[kCGWindowOwnerName as String] as? String,
                  !["Dock", "Window Server", "Smokey"].contains(owner),
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.9,
                  let rawBounds = info[kCGWindowBounds as String] as? NSDictionary else {
                return nil
            }

            var cgRect = CGRect.zero
            guard CGRectMakeWithDictionaryRepresentation(
                    rawBounds as CFDictionary, &cgRect) else {
                return nil
            }

            let rect = CGRect(x: cgRect.minX,
                              y: desktopTop - cgRect.maxY,
                              width: cgRect.width,
                              height: cgRect.height)
            // The top edge has to be somewhere Smokey can actually stand: on
            // this screen, below the menu bar, and above the floor. Full-height
            // and full-screen windows have no reachable ledge.
            guard rect.width >= 300, rect.height >= 180,
                  rect.intersects(visible),
                  rect.maxY < visible.maxY - 40,
                  rect.maxY > visible.minY + 120,
                  rect.height < visible.height - 20,
                  let number = info[kCGWindowNumber as String] as? Int else {
                return nil
            }
            return WindowSurface(id: CGWindowID(number), rect: rect)
        }
    }

    private func prepareFallLanding() {
        guard let win = window, let screen = win.screen ?? NSScreen.main else {
            return
        }

        let floorSurface = screen.visibleFrame.minY + 4
        let currentPaw = win.frame.minY + pawY
        let catX = win.frame.midX
        var landingSurfaceY = floorSurface
        var landingRect: CGRect?

        if exploresWindows {
            for surface in windowSurfaces(on: screen) {
                let rect = surface.rect
                let surfaceY = rect.maxY
                if catX > rect.minX + 24, catX < rect.maxX - 24,
                   surfaceY <= currentPaw + 2, surfaceY > landingSurfaceY {
                    landingSurfaceY = surfaceY
                    landingRect = rect
                    fallLandingWindowID = surface.id
                }
            }
        }

        if landingRect == nil { fallLandingWindowID = nil }
        fallLandingY = landingSurfaceY - pawY
        fallLandingSurface = landingRect
    }

    private func updateBlink(_ dt: Double) {
        blinkTimer -= dt
        if blinkTimer <= 0 { blinkTimer = Double.random(in: 2.2...5.5) }
        let into = max(0, 0.15 - blinkTimer)
        blinkAmount = into > 0 ? sin(into / 0.15 * .pi) : 0
    }

    private func updateEars(_ dt: Double) {
        earTimer -= dt
        if earTimer <= 0 { earTimer = Double.random(in: 2.5...7.0) }
        let into = max(0, 0.22 - earTimer)
        earTwitch = into > 0 ? sin(into / 0.22 * .pi * 2) : 0
    }

    private func updateTail(_ dt: Double) {
        // The tail trails the body and overshoots when he stops — a damped
        // spring driven by his own velocity, plus a slow resting sway.
        let drive = Double(-speed) * 0.005 + sin(t * 1.3) * 0.10 + sin(stepPhase) * 0.04
        let stiffness = 70.0, damping = 7.5
        tailVel += ((drive - tailAngle) * stiffness - tailVel * damping) * dt
        tailAngle += tailVel * dt
    }

    // MARK: Input

    override func mouseDown(with event: NSEvent) {
        if event.clickCount == 2, let handler = doubleClickHandler {
            handler(event)
            return
        }
        let p = NSEvent.mouseLocation
        dragOffset = NSPoint(x: p.x - (window?.frame.minX ?? 0),
                             y: p.y - (window?.frame.minY ?? 0))
        pressPoint = p
        dragging = false
        surprise = 1
        squash = 0.88
    }

    override func mouseDragged(with event: NSEvent) {
        guard let win = window else { return }
        let p = NSEvent.mouseLocation
        if !dragging, hypot(p.x - pressPoint.x, p.y - pressPoint.y) < 3 { return }
        dragging = true
        mood = .held
        rotation = 0
        speed = 0; targetSpeed = 0
        adventureRect = nil
        adventureWindowID = nil
        lockedScreen = nil
        win.setFrameOrigin(NSPoint(x: p.x - dragOffset.x, y: p.y - dragOffset.y))
    }

    override func mouseUp(with event: NSEvent) {
        rotation = 0
        prepareFallLanding()
        mood = .falling
        vy = dragging ? 0 : 190          // a plain click gets a small hop
        if dragging {
            speak("Wheee!", for: 1.4)
        } else if let petHandler {
            petHandler()
        } else {
            speak(Bool.random() ? "Mrrp!" : "Boop!", for: 1.4)
        }
        dragging = false
    }

    override func rightMouseDown(with event: NSEvent) {
        if let handler = contextMenuHandler {
            handler(event)
        } else {
            let menu = NSMenu()
            menu.addItem(withTitle: "Quit Smokey",
                         action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
            NSMenu.popUpContextMenu(menu, with: event, for: self)
        }
    }

    // MARK: Menu controls

    func sayHello() {
        surprise = 1
        speak("Hi! Good to see you.", for: 2.6)
    }

    /// Speaks a line from one of the awareness modules. Urgent lines also wake
    /// him up and jolt him, so a warning is hard to miss.
    func announce(_ remark: SmokeyRemark) {
        if remark.urgent {
            surprise = 1
            squash = 0.9
            if mood == .sleeping {
                mood = .idle
                moodTimer = 2
            }
        }
        speak(remark.text, for: remark.duration)
    }

    func comeHere() {
        guard let win = window, let screen = win.screen ?? NSScreen.main else { return }
        let bounds = screen.visibleFrame
        let mouse = NSEvent.mouseLocation
        let x = max(bounds.minX - canvas / 2,
                    min(bounds.maxX - canvas / 2, mouse.x - canvas / 2))
        let y = bounds.minY - pawY + 4
        win.setFrameOrigin(NSPoint(x: x, y: y))
        mood = .idle
        rotation = 0
        speed = 0
        targetSpeed = 0
        adventureRect = nil
        adventureWindowID = nil
        lockedScreen = nil
        moodTimer = 1.5
        speak("Here I am!", for: 2)
    }

    @discardableResult
    func togglePaused() -> Bool {
        paused.toggle()
        if paused {
            targetSpeed = 0
            speak("Nap mode.", for: 1.8)
        } else {
            moodTimer = min(moodTimer, 1)
            speak("Let's go!", for: 1.8)
        }
        return paused
    }

    @discardableResult
    func toggleWindowExploration() -> Bool {
        exploresWindows.toggle()
        speak(exploresWindows ? "Window adventures on!"
                              : "I'll stay on screen edges.",
              for: 2.4)
        return exploresWindows
    }

    func setPace(_ multiplier: CGFloat, name: String) {
        paceMultiplier = multiplier
        speak(name == "Playful" ? "Zoom!"
              : name == "Calm" ? "Easy does it." : "Nice pace.",
              for: 1.7)
    }

    // MARK: Drawing

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.setShouldAntialias(true)

        let walking = abs(speed) > 2
        let cycle = stepPhase
        let bob = walking ? abs(sin(cycle)) * 2.4 : sin(t * 1.5) * 0.8
        let sy = CGFloat(squash)

        ctx.saveGState()
        let hasFloorShadow = abs(rotation) < 0.01 &&
            (mood == .idle || mood == .sleeping || mood == .walking ||
             mood == .seekingWindow || mood == .windowTop)
        if hasFloorShadow { drawShadow(ctx, bob: bob) }

        ctx.translateBy(x: petCenterX, y: petCenterY + CGFloat(bob))
        ctx.rotate(by: rotation)
        ctx.scaleBy(x: facing, y: 1)
        ctx.translateBy(x: 0, y: -pawY)
        ctx.scaleBy(x: 1 / sy, y: sy)
        ctx.translateBy(x: 0, y: pawY)

        drawWindowsTail(ctx)
        drawWindowsLegs(ctx, cycle: cycle, walking: walking, far: true)
        drawWindowsBody(ctx)
        drawWindowsLegs(ctx, cycle: cycle, walking: walking, far: false)
        drawWindowsHead(ctx)

        ctx.restoreGState()

        if mood == .sleeping {
            let text = NSAttributedString(
                string: "z  z",
                attributes: [
                    .font: NSFont.systemFont(ofSize: 15, weight: .semibold),
                    .foregroundColor: NSColor(calibratedWhite: 0.25, alpha: 0.75)
                ])
            text.draw(at: NSPoint(x: 154, y: 136))
        }
    }

    private func drawShadow(_ ctx: CGContext, bob: Double) {
        let center = CGPoint(x: petCenterX - 2, y: petCenterY - pawY - 2)
        let shadow = CGGradient(
            colorsSpace: CGColorSpaceCreateDeviceRGB(),
            colors: [
                NSColor(srgbRed: 28 / 255, green: 29 / 255, blue: 35 / 255,
                        alpha: 72 / 255).cgColor,
                NSColor(srgbRed: 28 / 255, green: 29 / 255, blue: 35 / 255,
                        alpha: 0).cgColor
            ] as CFArray,
            locations: [0, 1])!
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.scaleBy(x: 1, y: 9 / 57)
        ctx.drawRadialGradient(shadow, startCenter: .zero, startRadius: 0,
                               endCenter: .zero, endRadius: 57, options: [])
        ctx.restoreGState()
    }

    private func drawTail(_ ctx: CGContext) {
        // A plume built from overlapping discs along a curve. The whole curve
        // pivots at the root, so the sway carries all the way to the tip.
        let a = CGFloat(tailAngle)
        let p0 = tailRoot
        var p1 = CGPoint(x: 16, y: 70)
        var p2 = CGPoint(x: 12, y: 96)
        var p3 = CGPoint(x: 30, y: 106)
        p1 = rotated(p1, around: p0, by: a * 0.4)
        p2 = rotated(p2, around: p0, by: a * 0.8)
        p3 = rotated(p3, around: p0, by: a)

        // The plume is a run of overlapping discs. They are collected into one
        // path per colour band and filled four times, rather than issuing a
        // separate fill for every disc.
        let steps = 18
        var spine: [CGPoint] = []
        let bands = [CGMutablePath(), CGMutablePath(), CGMutablePath(), CGMutablePath()]
        for i in 0...steps {
            let f = CGFloat(i) / CGFloat(steps)
            let p = cubicPoint(f, p0, p1, p2, p3)
            spine.append(p)
            // slim at the root, fullest through the middle, tapering to the tip
            let r = 3.0 + sin(f * .pi) * 3.8
            let band: Int
            if f > 0.76 { band = 3 } else if f > 0.62 { band = 2 } else { band = f < 0.25 ? 0 : 1 }
            bands[band].addEllipse(in: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2))
        }
        for (band, color) in zip(bands, [CC.grey, CC.greyLight, CC.whiteShade, CC.white]) {
            ctx.setFillColor(color)
            ctx.addPath(band)
            ctx.fillPath()
        }

        // a few short hairs off the plume so the edge isn't a clean tube —
        // kept subtle, or they read as stray sticks rather than fur
        ctx.setLineWidth(1)
        ctx.setLineCap(.round)
        for (i, f) in [0.38, 0.55, 0.72].enumerated() {
            let idx = Int(CGFloat(f) * CGFloat(steps))
            guard idx > 0, idx < spine.count - 1 else { continue }
            let p = spine[idx]
            let prev = spine[idx - 1]
            var nx = p.y - prev.y, ny = -(p.x - prev.x)
            let len = hypot(nx, ny); if len > 0 { nx /= len; ny /= len }
            let sign: CGFloat = i % 2 == 0 ? 1 : -1
            let r = 3.0 + sin(CGFloat(f) * .pi) * 3.8
            ctx.setStrokeColor(f > 0.7 ? CC.tailWispWhite : CC.tailWispGrey)
            ctx.move(to: CGPoint(x: p.x + nx * sign * r * 0.5, y: p.y + ny * sign * r * 0.5))
            ctx.addLine(to: CGPoint(x: p.x + nx * sign * (r + 2), y: p.y + ny * sign * (r + 2)))
            ctx.strokePath()
        }
    }

    private func drawLegs(_ ctx: CGContext, cycle: Double, walking: Bool, far: Bool) {
        // Diagonal gait: front and hind on one side swing opposite each other,
        // and the far side runs half a cycle behind the near side.
        let offset = far ? Double.pi : 0
        let dangle = (mood == .held) ? sin(t * 5.5 + offset) * 0.6 : nil

        // (x, isHind)
        let legs: [(CGFloat, Bool)] = far ? [(44, true), (76, false)] : [(52, true), (85, false)]

        for (i, leg) in legs.enumerated() {
            let ph = dangle ?? (walking ? sin(cycle + offset + (i == 0 ? .pi : 0)) : 0)
            let swing = CGFloat(ph) * 5.0
            let raise = max(0, CGFloat(ph)) * 4.0
            let x = leg.0 + swing
            let y = pawY + raise
            let top: CGFloat = leg.1 ? 58 : 56

            // hind legs stay grey; front legs are white like his real ones
            ctx.setFillColor(leg.1 ? (far ? CC.greyFar : CC.grey) : (far ? CC.whiteFar : CC.white))
            let r = CGRect(x: x - 3.9, y: y, width: 7.8, height: top - y)
            let capsule = CGPath(roundedRect: r, cornerWidth: 3.9, cornerHeight: 3.9, transform: nil)
            ctx.addPath(capsule)
            ctx.fillPath()
            // the white front legs need an edge or they disappear into the bib
            if !leg.1 {
                ctx.setStrokeColor(far ? CC.legEdgeFar : CC.legEdgeNear)
                ctx.setLineWidth(0.9)
                ctx.addPath(capsule)
                ctx.strokePath()
            }

            // paw
            ctx.setFillColor(far ? CC.whiteFar : CC.white)
            ctx.fillEllipse(in: CGRect(x: x - 5.6, y: y - 1.5, width: 11.2, height: 7))
            ctx.setStrokeColor(far ? CC.pawEdgeFar : CC.pawEdgeNear)
            ctx.setLineWidth(0.9)
            ctx.strokeEllipse(in: CGRect(x: x - 5.6, y: y - 1.5, width: 11.2, height: 7))
        }
    }

    private func drawBody(_ ctx: CGContext) {
        let body = Shapes.body

        ctx.saveGState()
        ctx.addPath(body)
        ctx.clip()

        // grey saddle over the back and hindquarters
        ctx.drawLinearGradient(Grad.body, start: CGPoint(x: 0, y: 82),
                               end: CGPoint(x: 0, y: 40), options: [])

        // White chest and belly. Drawn as soft radial washes rather than filled
        // shapes, so the colour change fades into the grey the way fur does
        // instead of looking like a bib stuck on the front.
        for (c, r) in [(CGPoint(x: 76, y: 45), CGFloat(21)),
                       (CGPoint(x: 88, y: 55), CGFloat(14))] {
            ctx.drawRadialGradient(Grad.whiteWash, startCenter: c, startRadius: 0,
                                   endCenter: c, endRadius: r, options: [])
        }

        // A soft shadow suggests the mass of the hindquarter without drawing a
        // hard ring across his side.
        let haunch = CGPoint(x: 40, y: 58)
        ctx.drawRadialGradient(Grad.haunch, startCenter: haunch, startRadius: 4,
                               endCenter: haunch, endRadius: 22, options: [])
        ctx.restoreGState()
    }

    private func drawHead(_ ctx: CGContext) {
        let tw = CGFloat(earTwitch)
        drawEar(ctx, cx: headCX - 12, cy: headCY + 13, tilt: -0.34 + tw * 0.20)
        drawEar(ctx, cx: headCX + 8,  cy: headCY + 15, tilt:  0.28 - tw * 0.16)

        // The neck ruff reads as a collar of fur the head sits inside.
        ctx.setFillColor(CC.white)
        ctx.addPath(Shapes.ruff)
        ctx.fillPath()

        let head = Shapes.head
        ctx.saveGState()
        ctx.addPath(head)
        ctx.clip()
        ctx.drawLinearGradient(Grad.head, start: CGPoint(x: 0, y: headCY + headR),
                               end: CGPoint(x: 0, y: headCY - headR), options: [])
        // white muzzle, and the blaze running up between the eyes
        ctx.setFillColor(CC.white)
        ctx.addPath(Shapes.muzzle)
        ctx.fillPath()
        ctx.addPath(Shapes.blaze)
        ctx.fillPath()
        ctx.restoreGState()

        drawEyes(ctx)
        drawMuzzle(ctx)
    }

    private func drawEar(_ ctx: CGContext, cx: CGFloat, cy: CGFloat, tilt: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: cx, y: cy)
        ctx.rotate(by: tilt)

        let outer = CGMutablePath()
        outer.move(to: CGPoint(x: -7, y: -5))
        outer.addQuadCurve(to: CGPoint(x: 0, y: 12), control: CGPoint(x: -6.5, y: 6))
        outer.addQuadCurve(to: CGPoint(x: 7, y: -5), control: CGPoint(x: 6.5, y: 6))
        outer.closeSubpath()
        ctx.setFillColor(CC.grey)
        ctx.addPath(outer); ctx.fillPath()

        let inner = CGMutablePath()
        inner.move(to: CGPoint(x: -3.8, y: -3.4))
        inner.addQuadCurve(to: CGPoint(x: 0, y: 7), control: CGPoint(x: -3.4, y: 3.4))
        inner.addQuadCurve(to: CGPoint(x: 3.8, y: -3.4), control: CGPoint(x: 3.4, y: 3.4))
        inner.closeSubpath()
        ctx.setFillColor(CC.earInner)
        ctx.addPath(inner); ctx.fillPath()

        // the wispy tufts a longhair carries inside the ear
        ctx.setStrokeColor(CC.earTuft)
        ctx.setLineWidth(1)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: -2.5, y: -2)); ctx.addLine(to: CGPoint(x: -5, y: 4))
        ctx.move(to: CGPoint(x: 2, y: -2));    ctx.addLine(to: CGPoint(x: 4.5, y: 4))
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawEyes(_ ctx: CGContext) {
        let open = CGFloat(1 - blinkAmount)
        let grow = 1 + CGFloat(surprise) * 0.3
        let look = eyeLook * 1.4

        for (dx, scale) in [(CGFloat(-8), CGFloat(0.9)), (CGFloat(6), CGFloat(1.0))] {
            let cx = headCX + dx + look
            let cy = headCY + 2

            if open < 0.16 {
                ctx.setStrokeColor(CC.inkFill)
                ctx.setLineWidth(1.6)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: cx - 3.6 * scale, y: cy))
                ctx.addQuadCurve(to: CGPoint(x: cx + 3.6 * scale, y: cy),
                                 control: CGPoint(x: cx, y: cy - 2.8))
                ctx.strokePath()
                continue
            }

            let ew = 7.8 * scale * grow
            let eh = 8.4 * scale * grow * open
            let eye = CGRect(x: cx - ew / 2, y: cy - eh / 2, width: ew, height: eh)

            ctx.saveGState()
            ctx.addEllipse(in: eye)
            ctx.clip()
            ctx.drawLinearGradient(Grad.eye, start: CGPoint(x: 0, y: eye.maxY),
                                   end: CGPoint(x: 0, y: eye.minY), options: [])
            ctx.setFillColor(CC.inkFill)
            ctx.fillEllipse(in: CGRect(x: cx - 1.5, y: cy - eh / 2, width: 3.0, height: eh))
            ctx.restoreGState()

            ctx.setStrokeColor(CC.eyeEdge)
            ctx.setLineWidth(1)
            ctx.strokeEllipse(in: eye)

            ctx.setFillColor(CC.catchlight)
            ctx.fillEllipse(in: CGRect(x: cx + 0.5, y: cy + eh / 4 - 0.5, width: 2.1, height: 2.1))
        }
    }

    private func drawMuzzle(_ ctx: CGContext) {
        let nx = headCX + 6, ny = headCY - 5

        let nose = CGMutablePath()
        nose.move(to: CGPoint(x: nx - 3, y: ny + 1.8))
        nose.addLine(to: CGPoint(x: nx + 3, y: ny + 1.8))
        nose.addQuadCurve(to: CGPoint(x: nx, y: ny - 2.4), control: CGPoint(x: nx + 1.4, y: ny - 1.4))
        nose.addQuadCurve(to: CGPoint(x: nx - 3, y: ny + 1.8), control: CGPoint(x: nx - 1.4, y: ny - 1.4))
        nose.closeSubpath()
        ctx.setFillColor(CC.nose)
        ctx.addPath(nose); ctx.fillPath()

        ctx.setStrokeColor(CC.mouth)
        ctx.setLineWidth(1.1)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: nx, y: ny - 2.2))
        ctx.addLine(to: CGPoint(x: nx, y: ny - 4))
        ctx.move(to: CGPoint(x: nx, y: ny - 4))
        ctx.addQuadCurve(to: CGPoint(x: nx - 4, y: ny - 3.6), control: CGPoint(x: nx - 2.1, y: ny - 5.6))
        ctx.move(to: CGPoint(x: nx, y: ny - 4))
        ctx.addQuadCurve(to: CGPoint(x: nx + 4, y: ny - 3.6), control: CGPoint(x: nx + 2.1, y: ny - 5.6))
        ctx.strokePath()

        // Whiskers sweep forward only. Ones drawn backwards land on top of his
        // own body and read as scratches, and they'd also overflow the window
        // when he turns around.
        ctx.setStrokeColor(CC.whisker)
        ctx.setLineWidth(0.9)
        for (dy, len) in [(CGFloat(2), CGFloat(13)), (CGFloat(-0.5), CGFloat(14.5)),
                          (CGFloat(-3), CGFloat(12))] {
            ctx.move(to: CGPoint(x: nx + 3, y: ny + dy))
            ctx.addQuadCurve(to: CGPoint(x: nx + 3 + len, y: ny + dy - 2),
                             control: CGPoint(x: nx + 3 + len * 0.5, y: ny + dy + 1.2))
        }
        ctx.strokePath()
    }

    // MARK: Shared Windows visual design

    private func drawWindowsTail(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: tailRoot.x, y: tailRoot.y)
        ctx.rotate(by: CGFloat(tailAngle) * 32 * .pi / 180)
        ctx.translateBy(x: -tailRoot.x, y: -tailRoot.y)

        let tail = CGMutablePath()
        tail.move(to: CGPoint(x: -42, y: 3))
        tail.addCurve(to: CGPoint(x: -58, y: 55),
                      control1: CGPoint(x: -62, y: 7),
                      control2: CGPoint(x: -75, y: 36))
        ctx.setStrokeColor(CC.grey)
        ctx.setLineWidth(13)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.addPath(tail)
        ctx.strokePath()

        let highlight = CGMutablePath()
        highlight.move(to: CGPoint(x: -65, y: 34))
        highlight.addCurve(to: CGPoint(x: -57, y: 55),
                           control1: CGPoint(x: -69, y: 43),
                           control2: CGPoint(x: -64, y: 52))
        ctx.setStrokeColor(CC.white)
        ctx.setLineWidth(12)
        ctx.addPath(highlight)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawWindowsLegs(_ ctx: CGContext, cycle: Double,
                                 walking: Bool, far: Bool) {
        let offset = far ? Double.pi : 0
        let legs: [(CGFloat, Bool)] = far
            ? [(-28, true), (12, false)]
            : [(-18, true), (27, false)]

        ctx.saveGState()
        ctx.setAlpha(far ? 0.68 : 1)
        for (i, leg) in legs.enumerated() {
            let movement: Double
            if mood == .held {
                movement = sin(t * 5.5 + offset + Double(i) * .pi) * 0.7
            } else {
                movement = walking
                    ? sin(cycle + offset + (i == 0 ? .pi : 0))
                    : 0
            }

            let swing = CGFloat(movement) * 5.2
            let raise = max(0, CGFloat(movement)) * 4.2
            let x = leg.0 + swing
            let topY = -17 - raise
            let legHeight = max(1, topY + pawY)

            ctx.setFillColor(leg.1 ? CC.grey : CC.white)
            let legRect = CGRect(x: x - 4.2, y: -pawY,
                                 width: 8.4, height: legHeight)
            let capsule = CGPath(roundedRect: legRect, cornerWidth: 4.2,
                                 cornerHeight: 4.2, transform: nil)
            ctx.addPath(capsule)
            ctx.fillPath()
            if !leg.1 {
                ctx.setStrokeColor(CC.whiteShade)
                ctx.setLineWidth(0.8)
                ctx.addPath(capsule)
                ctx.strokePath()
            }

            let paw = CGRect(x: x + 1.1 - 6.5, y: -pawY - 4.2,
                             width: 13, height: 8.4)
            ctx.setFillColor(CC.white)
            ctx.fillEllipse(in: paw)
            ctx.setStrokeColor(CC.whiteShade)
            ctx.setLineWidth(0.8)
            ctx.strokeEllipse(in: paw)
        }
        ctx.restoreGState()
    }

    private func drawWindowsBody(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.addPath(Shapes.body)
        ctx.clip()
        ctx.drawLinearGradient(Grad.body, start: CGPoint(x: 0, y: 31),
                               end: CGPoint(x: 0, y: -31), options: [])
        ctx.restoreGState()

        ctx.setStrokeColor(CC.softOutline)
        ctx.setLineWidth(0.8)
        ctx.addPath(Shapes.body)
        ctx.strokePath()

        ctx.setFillColor(CC.white)
        ctx.addPath(Shapes.chest)
        ctx.fillPath()

        ctx.saveGState()
        ctx.translateBy(x: 11, y: -15)
        ctx.scaleBy(x: 1, y: 17 / 29)
        ctx.drawRadialGradient(Grad.whiteWash, startCenter: .zero, startRadius: 0,
                               endCenter: .zero, endRadius: 29, options: [])
        ctx.restoreGState()

        ctx.saveGState()
        ctx.translateBy(x: -31, y: -4)
        ctx.scaleBy(x: 19 / 20, y: 1)
        ctx.drawRadialGradient(Grad.haunch, startCenter: .zero, startRadius: 4,
                               endCenter: .zero, endRadius: 20, options: [])
        ctx.restoreGState()
    }

    private func drawWindowsHead(_ ctx: CGContext) {
        let tw = CGFloat(earTwitch)
        drawWindowsEar(ctx, center: CGPoint(x: 37, y: 40),
                       angle: (17 - tw * 12) * .pi / 180)
        drawWindowsEar(ctx, center: CGPoint(x: 57, y: 41),
                       angle: (-15 + tw * 10) * .pi / 180)

        ctx.setFillColor(CC.white)
        ctx.fillEllipse(in: CGRect(x: 20, y: -9, width: 36, height: 34))

        let head = CGRect(x: 23, y: 1, width: 48, height: 44)
        ctx.saveGState()
        ctx.addEllipse(in: head)
        ctx.clip()
        ctx.drawLinearGradient(Grad.head, start: CGPoint(x: 0, y: 45),
                               end: CGPoint(x: 0, y: 1), options: [])
        ctx.restoreGState()

        ctx.setStrokeColor(CC.softOutline)
        ctx.setLineWidth(0.8)
        ctx.strokeEllipse(in: head)

        ctx.setFillColor(CC.white)
        ctx.addPath(Shapes.muzzle)
        ctx.fillPath()
        ctx.addPath(Shapes.blaze)
        ctx.fillPath()

        drawWindowsEyes(ctx)
        drawWindowsMuzzle(ctx)
    }

    private func drawWindowsEar(_ ctx: CGContext, center: CGPoint,
                                angle: CGFloat) {
        ctx.saveGState()
        ctx.translateBy(x: center.x, y: center.y)
        ctx.rotate(by: angle)

        let outer = CGMutablePath()
        outer.move(to: CGPoint(x: -9, y: -6))
        outer.addLine(to: CGPoint(x: 0, y: 16))
        outer.addLine(to: CGPoint(x: 9, y: -6))
        outer.closeSubpath()
        ctx.setFillColor(CC.grey)
        ctx.addPath(outer)
        ctx.fillPath()
        ctx.setStrokeColor(CC.softOutline)
        ctx.setLineWidth(0.8)
        ctx.addPath(outer)
        ctx.strokePath()

        let inner = CGMutablePath()
        inner.move(to: CGPoint(x: -5, y: -3))
        inner.addLine(to: CGPoint(x: 0, y: 10))
        inner.addLine(to: CGPoint(x: 5, y: -3))
        inner.closeSubpath()
        ctx.setFillColor(CC.earInner)
        ctx.addPath(inner)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private func drawWindowsEyes(_ ctx: CGContext) {
        let open = max(0.05, min(1, CGFloat(1 - blinkAmount)))
        let grow = 1 + CGFloat(surprise) * 0.22

        for (baseX, scale) in [(CGFloat(40), CGFloat(0.93)),
                               (CGFloat(55), CGFloat(1.0))] {
            let cx = baseX + eyeLook * 1.5
            let cy: CGFloat = 25

            if open < 0.17 {
                ctx.setStrokeColor(CC.inkFill)
                ctx.setLineWidth(1.6)
                ctx.setLineCap(.round)
                ctx.move(to: CGPoint(x: cx - 4, y: cy))
                ctx.addCurve(to: CGPoint(x: cx + 4, y: cy),
                             control1: CGPoint(x: cx - 2, y: cy - 2.8),
                             control2: CGPoint(x: cx + 2, y: cy - 2.8))
                ctx.strokePath()
                continue
            }

            let width = 8.8 * scale * grow
            let height = 10.4 * open * grow
            let eye = CGRect(x: cx - width / 2, y: cy - height / 2,
                             width: width, height: height)

            ctx.saveGState()
            ctx.addEllipse(in: eye)
            ctx.clip()
            ctx.drawLinearGradient(Grad.eye, start: CGPoint(x: 0, y: eye.maxY),
                                   end: CGPoint(x: 0, y: eye.minY), options: [])
            let pupilX = cx + eyeLook * 0.5
            let pupilRadiusY = max(2.2, height / 2)
            ctx.setFillColor(CC.inkFill)
            ctx.fillEllipse(in: CGRect(x: pupilX - 1.55,
                                       y: cy - pupilRadiusY,
                                       width: 3.1,
                                       height: pupilRadiusY * 2))
            ctx.restoreGState()

            ctx.setStrokeColor(CC.eyeEdge)
            ctx.setLineWidth(0.8)
            ctx.strokeEllipse(in: eye)

            ctx.setFillColor(CC.catchlight)
            ctx.fillEllipse(in: CGRect(x: cx + 0.65,
                                       y: cy + height * 0.22 - 1.15,
                                       width: 2.3, height: 2.3))
        }
    }

    private func drawWindowsMuzzle(_ ctx: CGContext) {
        let nose = CGMutablePath()
        nose.move(to: CGPoint(x: 48, y: 16))
        nose.addLine(to: CGPoint(x: 55, y: 16))
        nose.addCurve(to: CGPoint(x: 48, y: 16),
                      control1: CGPoint(x: 54, y: 12),
                      control2: CGPoint(x: 50, y: 12))
        nose.closeSubpath()
        ctx.setFillColor(CC.nose)
        ctx.addPath(nose)
        ctx.fillPath()

        ctx.setStrokeColor(CC.mouth)
        ctx.setLineWidth(1.15)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 51.5, y: 13))
        ctx.addLine(to: CGPoint(x: 51.5, y: 10))
        ctx.addCurve(to: CGPoint(x: 45, y: 9),
                     control1: CGPoint(x: 49, y: 7),
                     control2: CGPoint(x: 46, y: 8))
        ctx.move(to: CGPoint(x: 51.5, y: 10))
        ctx.addCurve(to: CGPoint(x: 58, y: 9),
                     control1: CGPoint(x: 54, y: 7),
                     control2: CGPoint(x: 57, y: 8))
        ctx.strokePath()

        ctx.setStrokeColor(CC.whisker)
        ctx.setLineWidth(1.05)
        ctx.setLineCap(.round)
        for y in [CGFloat(15), CGFloat(11.5), CGFloat(8)] {
            ctx.move(to: CGPoint(x: 57, y: y))
            ctx.addCurve(to: CGPoint(x: 75, y: y - 1),
                         control1: CGPoint(x: 63, y: y + 1),
                         control2: CGPoint(x: 69, y: y + 1))
        }
        ctx.strokePath()
    }

    // MARK: Preview support

    /// Runs the tail spring to its steady state for the current speed, without
    /// advancing `t` or touching the window. Lets the preview harness capture a
    /// settled pose instead of one caught mid-wobble.
    func settleTail(iterations: Int = 600) {
        for _ in 0..<iterations { updateTail(1.0 / 120.0) }
    }
}
