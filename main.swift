import Cocoa

final class PetWindow: NSWindow {
    // Never steal keyboard focus from whatever the user is actually doing.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: PetWindow!
    private var view: CatView!
    private var timer: Timer?
    private var last = CACurrentMediaTime()

    func applicationDidFinishLaunching(_ notification: Notification) {
        let screen = NSScreen.main ?? NSScreen.screens[0]
        let frame = NSRect(x: screen.visibleFrame.midX - canvas / 2,
                           y: screen.visibleFrame.minY - 30 + 4,
                           width: canvas, height: canvas)

        window = PetWindow(contentRect: frame, styleMask: [.borderless],
                           backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .stationary,
                                     .fullScreenAuxiliary, .ignoresCycle]

        view = CatView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        window.contentView = view
        window.orderFrontRegardless()

        // 30fps is plenty for a slow-walking ornament, and halves the cost of
        // something that is meant to run all day without being noticed.
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            let dt = min(1.0 / 15.0, now - self.last)   // clamp so a stall can't teleport him
            self.last = now
            self.view.advance(dt)
        }
        RunLoop.main.add(t, forMode: .common)           // keeps animating while menus are open
        timer = t
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)                     // no Dock icon, no menu bar
app.run()
