import Cocoa
import ServiceManagement

final class PetWindow: NSWindow {
    // Never steal keyboard focus from whatever the user is actually doing.
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class SpeechBubbleView: NSView {
    var text = "" {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let bubbleRect = NSRect(x: 4, y: 12, width: bounds.width - 8,
                                height: bounds.height - 16)
        let bubble = NSBezierPath(roundedRect: bubbleRect, xRadius: 13, yRadius: 13)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.22)
        shadow.shadowBlurRadius = 5
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        NSColor(calibratedWhite: 1, alpha: 0.96).setFill()
        bubble.fill()
        NSGraphicsContext.restoreGraphicsState()

        NSColor(calibratedWhite: 0.25, alpha: 0.24).setStroke()
        bubble.lineWidth = 1
        bubble.stroke()

        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: bounds.midX - 11, y: 13))
        tail.line(to: NSPoint(x: bounds.midX, y: 2))
        tail.line(to: NSPoint(x: bounds.midX + 9, y: 13))
        tail.close()
        NSColor(calibratedWhite: 1, alpha: 0.96).setFill()
        tail.fill()

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byTruncatingTail
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold),
            .foregroundColor: NSColor(calibratedRed: 0.20, green: 0.21,
                                      blue: 0.25, alpha: 1),
            .paragraphStyle: paragraph
        ]
        (text as NSString).draw(in: NSRect(x: 15, y: 24,
                                           width: bounds.width - 30, height: 20),
                                withAttributes: attributes)
    }
}

final class SpeechBubbleController {
    private let window: PetWindow
    private let view: SpeechBubbleView
    private var remaining: TimeInterval = 0
    private var age: TimeInterval = 0

    init() {
        let frame = NSRect(x: 0, y: 0, width: 220, height: 64)
        window = PetWindow(contentRect: frame, styleMask: [.borderless],
                           backing: .buffered, defer: false)
        window.isOpaque = false
        window.backgroundColor = .clear
        window.hasShadow = false
        window.level = .floating
        window.ignoresMouseEvents = true
        window.collectionBehavior = [.canJoinAllSpaces, .stationary,
                                     .fullScreenAuxiliary, .ignoresCycle]

        view = SpeechBubbleView(frame: frame)
        window.contentView = view
    }

    func show(_ text: String, for duration: TimeInterval) {
        view.text = text
        remaining = duration
        age = 0
        window.alphaValue = 0
        window.orderFrontRegardless()
    }

    func advance(_ dt: TimeInterval, following catWindow: NSWindow) {
        guard remaining > 0 else { return }
        age += dt
        remaining = max(0, remaining - dt)

        if remaining <= 0 {
            window.orderOut(nil)
            return
        }

        window.alphaValue = min(1, min(age / 0.16, remaining / 0.38))

        let cat = catWindow.frame
        let visible = (catWindow.screen ?? NSScreen.main)?.visibleFrame ?? .zero
        let above = cat.maxY - 4
        let y = above + window.frame.height <= visible.maxY
            ? above
            : cat.minY - window.frame.height + 8
        window.setFrameOrigin(NSPoint(x: cat.midX - window.frame.width / 2, y: y))
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var window: PetWindow!
    private var view: CatView!
    private var bubble: SpeechBubbleController!
    private var timer: Timer?
    private var last = CACurrentMediaTime()
    private var statusItem: NSStatusItem!
    private var statusMenu: NSMenu!
    private var pauseItem: NSMenuItem!
    private var exploreItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var speedItems: [String: NSMenuItem] = [:]
    private var speedName = "Normal"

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

        bubble = SpeechBubbleController()
        view = CatView(frame: NSRect(origin: .zero, size: frame.size))
        view.wantsLayer = true
        view.speechHandler = { [weak self] text, duration in
            self?.bubble.show(text, for: duration)
        }
        view.contextMenuHandler = { [weak self, weak view] event in
            guard let self, let view else { return }
            let menu = self.makeMenu()
            NSMenu.popUpContextMenu(menu, with: event, for: view)
        }
        window.contentView = view
        window.orderFrontRegardless()

        configureStatusItem()

        // 30fps is plenty for a slow-walking ornament.
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            let dt = min(1.0 / 15.0, now - self.last)
            self.last = now
            self.view.advance(dt)
            self.bubble.advance(dt, following: self.window)
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🐈"
        statusItem.button?.toolTip = "Smokey Pet"
        statusMenu = makeMenu(capturingItems: true)
        statusItem.menu = statusMenu
        refreshMenuState()
    }

    private func makeMenu(capturingItems: Bool = false) -> NSMenu {
        let menu = NSMenu(title: "Smokey Pet")
        menu.addItem(item("Say hello", #selector(sayHello)))
        menu.addItem(item("Come here", #selector(comeHere)))
        menu.addItem(.separator())

        let explore = item("Explore app windows", #selector(toggleExploration))
        explore.state = view?.exploresWindows == true ? .on : .off
        menu.addItem(explore)

        let pause = item("Pause roaming", #selector(togglePaused))
        pause.state = view?.paused == true ? .on : .off
        menu.addItem(pause)

        let speed = NSMenuItem(title: "Movement speed", action: nil,
                               keyEquivalent: "")
        let speedMenu = NSMenu(title: "Movement speed")
        let calm = item("Calm", #selector(setCalm))
        let normal = item("Normal", #selector(setNormal))
        let playful = item("Playful", #selector(setPlayful))
        for speedItem in [calm, normal, playful] {
            speedItem.state = speedItem.title == speedName ? .on : .off
            speedMenu.addItem(speedItem)
        }
        speed.submenu = speedMenu
        menu.addItem(speed)
        menu.addItem(.separator())

        let login = item("Start Smokey with macOS", #selector(toggleLoginItem))
        if #available(macOS 13.0, *) {
            login.state = SMAppService.mainApp.status == .enabled ? .on : .off
        } else {
            login.isEnabled = false
        }
        menu.addItem(login)
        menu.addItem(item("About Smokey", #selector(showAbout)))
        menu.addItem(.separator())
        menu.addItem(item("Quit Smokey", #selector(quit)))

        if capturingItems {
            exploreItem = explore
            pauseItem = pause
            loginItem = login
            speedItems = ["Calm": calm, "Normal": normal, "Playful": playful]
        }
        return menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let result = NSMenuItem(title: title, action: action, keyEquivalent: "")
        result.target = self
        return result
    }

    private func refreshMenuState() {
        pauseItem?.state = view?.paused == true ? .on : .off
        exploreItem?.state = view?.exploresWindows == true ? .on : .off
        for (name, item) in speedItems {
            item.state = name == speedName ? .on : .off
        }
        if #available(macOS 13.0, *) {
            loginItem?.state = SMAppService.mainApp.status == .enabled ? .on : .off
        }
    }

    @objc private func sayHello() { view.sayHello() }
    @objc private func comeHere() { view.comeHere() }

    @objc private func togglePaused() {
        view.togglePaused()
        refreshMenuState()
    }

    @objc private func toggleExploration() {
        view.toggleWindowExploration()
        refreshMenuState()
    }

    @objc private func setCalm() {
        speedName = "Calm"
        view.setPace(0.72, name: speedName)
        refreshMenuState()
    }

    @objc private func setNormal() {
        speedName = "Normal"
        view.setPace(1, name: speedName)
        refreshMenuState()
    }

    @objc private func setPlayful() {
        speedName = "Playful"
        view.setPace(1.38, name: speedName)
        refreshMenuState()
    }

    @objc private func toggleLoginItem() {
        guard #available(macOS 13.0, *) else { return }
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "Could not change the login setting"
            alert.informativeText = error.localizedDescription
            alert.alertStyle = .warning
            alert.runModal()
        }
        refreshMenuState()
    }

    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = "Smokey Pet 2.0"
        alert.informativeText =
            "A friendly offline desktop cat for macOS and Windows. " +
            "Smokey walks, naps, watches the pointer, talks, climbs screen edges, " +
            "and explores suitable app-window borders."
        alert.addButton(withTitle: "OK")
        alert.runModal()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        if let statusItem {
            NSStatusBar.system.removeStatusItem(statusItem)
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
