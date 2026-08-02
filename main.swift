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
    var urgent = false {
        didSet { needsDisplay = true }
    }

    override var isFlipped: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)

        let bubbleRect = NSRect(x: 4, y: 12, width: bounds.width - 8,
                                height: bounds.height - 16)
        let bubble = NSBezierPath(roundedRect: bubbleRect, xRadius: 13, yRadius: 13)

        let fill = urgent
            ? NSColor(calibratedRed: 1.0, green: 0.96, blue: 0.86, alpha: 0.97)
            : NSColor(calibratedWhite: 1, alpha: 0.96)

        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.22)
        shadow.shadowBlurRadius = 5
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        fill.setFill()
        bubble.fill()
        NSGraphicsContext.restoreGraphicsState()

        (urgent ? NSColor(calibratedRed: 0.85, green: 0.55, blue: 0.16, alpha: 0.55)
                : NSColor(calibratedWhite: 0.25, alpha: 0.24)).setStroke()
        bubble.lineWidth = 1
        bubble.stroke()

        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: bounds.midX - 11, y: 13))
        tail.line(to: NSPoint(x: bounds.midX, y: 2))
        tail.line(to: NSPoint(x: bounds.midX + 9, y: 13))
        tail.close()
        fill.setFill()
        tail.fill()

        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineBreakMode = .byWordWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13.5, weight: .semibold),
            .foregroundColor: NSColor(calibratedRed: 0.20, green: 0.21,
                                      blue: 0.25, alpha: 1),
            .paragraphStyle: paragraph
        ]
        (text as NSString).draw(in: NSRect(x: 15, y: 18,
                                           width: bounds.width - 30, height: 38),
                                withAttributes: attributes)
    }
}

final class SpeechBubbleController {
    private let window: PetWindow
    private let view: SpeechBubbleView
    private var remaining: TimeInterval = 0
    private var age: TimeInterval = 0
    private var showingUrgent = false

    init() {
        let frame = NSRect(x: 0, y: 0, width: 250, height: 78)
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

    /// An urgent remark interrupts chatter; chatter never interrupts a warning.
    func show(_ text: String, for duration: TimeInterval, urgent: Bool = false) {
        if showingUrgent && !urgent && remaining > 0 { return }
        showingUrgent = urgent
        view.text = text
        view.urgent = urgent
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
            showingUrgent = false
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
        let x = min(max(visible.minX + 4, cat.midX - window.frame.width / 2),
                    visible.maxX - window.frame.width - 4)
        window.setFrameOrigin(NSPoint(x: x, y: y))
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var window: PetWindow!
    private var view: CatView!
    private var bubble: SpeechBubbleController!
    private var timer: Timer?
    private var last = CACurrentMediaTime()
    private var statusItem: NSStatusItem!

    private let store = SmokeyStore.shared
    private let watch = SystemWatch()
    private let companion = WorkCompanion()
    private let actions = QuickActions()
    private let personality = Personality()

    private var speedName = "Normal"

    func applicationDidFinishLaunching(_ notification: Notification) {
        store.mutate { $0.launches += 1 }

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
        view.externalChatter = true
        view.exploresWindows = store.state.exploresWindows
        view.speechHandler = { [weak self] text, duration in
            self?.bubble.show(text, for: duration)
        }
        view.contextMenuHandler = { [weak self, weak view] event in
            guard let self, let view else { return }
            NSMenu.popUpContextMenu(self.buildMenu(), with: event, for: view)
        }
        view.doubleClickHandler = { [weak self, weak view] event in
            guard let self, let view else { return }
            NSMenu.popUpContextMenu(self.buildQuickActionsMenu(), with: event,
                                    for: view)
        }
        view.petHandler = { [weak self] in
            guard let self else { return }
            self.say(self.personality.registerPet())
        }
        view.napHandler = { [weak self] in
            self?.store.mutate { $0.naps += 1 }
        }
        window.contentView = view
        window.orderFrontRegardless()

        applyStoredSpeed()
        configureStatusItem()
        wireRemarks()

        say(personality.launchGreeting())

        // 30fps is plenty for a slow-walking ornament.
        let t = Timer(timeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            let now = CACurrentMediaTime()
            let dt = min(1.0 / 15.0, now - self.last)
            self.last = now
            self.step(dt)
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func step(_ dt: Double) {
        view.advance(dt)
        bubble.advance(dt, following: window)

        watch.advance(dt)
        companion.advance(dt)
        actions.advance(dt)

        // The cat mirrors the human: away from the desk means nap time.
        view.drowsy = companion.userIsIdle
        view.calmMode = companion.focusIntensity > 0.75

        if let thought = personality.ambientThought(dt, companion: companion) {
            say(thought)
        }

        store.mutate { $0.secondsAwake += dt }
        store.tick(dt)
    }

    private func wireRemarks() {
        let deliver: (SmokeyRemark) -> Void = { [weak self] remark in
            self?.say(remark)
        }
        watch.onRemark = deliver
        companion.onRemark = deliver
        actions.onRemark = deliver
        watch.enabled = store.state.watchdogEnabled
        companion.enabled = store.state.companionEnabled
    }

    private func say(_ remark: SmokeyRemark) {
        bubble.show(remark.text, for: remark.duration, urgent: remark.urgent)
        if remark.urgent { view.announce(remark) }
    }

    private func applyStoredSpeed() {
        speedName = store.state.speedName
        switch speedName {
        case "Calm":    view.paceMultiplier = 0.72
        case "Playful": view.paceMultiplier = 1.38
        default:        view.paceMultiplier = 1
        }
    }

    // MARK: Menus

    private func configureStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        statusItem.button?.title = "🐈"
        statusItem.button?.toolTip = "Smokey Pet"
        let menu = NSMenu(title: "Smokey Pet")
        menu.delegate = self
        statusItem.menu = menu
    }

    /// Rebuilt on every open so live values (timer, battery, clipboard) are
    /// always current.
    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === statusItem.menu else { return }
        menu.removeAllItems()
        populate(menu)
    }

    private func buildMenu() -> NSMenu {
        let menu = NSMenu(title: "Smokey Pet")
        populate(menu)
        return menu
    }

    private func populate(_ menu: NSMenu) {
        menu.addItem(header(companion.statusSummary()))
        menu.addItem(header(watch.statusSummary()))
        menu.addItem(.separator())

        menu.addItem(item("Say hello", #selector(sayHello)))
        menu.addItem(item("Come here", #selector(comeHere)))
        menu.addItem(.separator())

        let focusTitle = companion.isRunning ? "Stop focus timer" : "Start focus timer"
        menu.addItem(item(focusTitle, #selector(toggleFocus)))

        let length = NSMenuItem(title: "Session length", action: nil, keyEquivalent: "")
        let lengthMenu = NSMenu(title: "Session length")
        for minutes in [15, 25, 50] {
            let entry = item("\(minutes) minutes", #selector(setSessionLength(_:)))
            entry.representedObject = minutes
            entry.state = store.state.workMinutes == minutes ? .on : .off
            lengthMenu.addItem(entry)
        }
        length.submenu = lengthMenu
        menu.addItem(length)
        menu.addItem(.separator())

        let quick = NSMenuItem(title: "Quick actions", action: nil, keyEquivalent: "")
        quick.submenu = buildQuickActionsMenu()
        menu.addItem(quick)
        menu.addItem(.separator())

        let explore = item("Explore app windows", #selector(toggleExploration))
        explore.state = view.exploresWindows ? .on : .off
        menu.addItem(explore)

        let pause = item("Pause roaming", #selector(togglePaused))
        pause.state = view.paused ? .on : .off
        menu.addItem(pause)

        let speed = NSMenuItem(title: "Movement speed", action: nil, keyEquivalent: "")
        let speedMenu = NSMenu(title: "Movement speed")
        for name in ["Calm", "Normal", "Playful"] {
            let entry = item(name, #selector(setSpeed(_:)))
            entry.representedObject = name
            entry.state = name == speedName ? .on : .off
            speedMenu.addItem(entry)
        }
        speed.submenu = speedMenu
        menu.addItem(speed)

        let watchdog = item("Watch system health", #selector(toggleWatchdog))
        watchdog.state = store.state.watchdogEnabled ? .on : .off
        menu.addItem(watchdog)

        let nudges = item("Break and focus nudges", #selector(toggleCompanion))
        nudges.state = store.state.companionEnabled ? .on : .off
        menu.addItem(nudges)
        menu.addItem(.separator())

        menu.addItem(item("Smokey's diary…", #selector(showDiary)))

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
    }

    private func buildQuickActionsMenu() -> NSMenu {
        let menu = NSMenu(title: "Quick actions")

        menu.addItem(item("Capture a region", #selector(captureScreenshot)))
        menu.addItem(item("Open Downloads", #selector(revealDownloads)))
        menu.addItem(item("Toggle dark mode", #selector(toggleDarkMode)))
        menu.addItem(item("Sleep the display", #selector(sleepDisplay)))
        menu.addItem(item("Lock the screen", #selector(lockScreen)))
        menu.addItem(item("Empty Trash…", #selector(emptyTrash)))
        menu.addItem(.separator())

        let clipboard = NSMenuItem(title: "Clipboard history", action: nil,
                                   keyEquivalent: "")
        let clipboardMenu = NSMenu(title: "Clipboard history")
        if actions.clipboard.isEmpty {
            clipboardMenu.addItem(header("Nothing copied yet"))
        } else {
            for entry in actions.clipboard {
                let row = item(QuickActions.label(for: entry),
                               #selector(restoreClipboard(_:)))
                row.representedObject = entry
                clipboardMenu.addItem(row)
            }
            clipboardMenu.addItem(.separator())
            clipboardMenu.addItem(item("Clear history", #selector(clearClipboard)))
        }
        clipboard.submenu = clipboardMenu
        menu.addItem(clipboard)

        let pinned = NSMenuItem(title: "Pinned apps", action: nil, keyEquivalent: "")
        let pinnedMenu = NSMenu(title: "Pinned apps")
        for path in store.state.pinnedApps {
            let row = item(QuickActions.appName(for: path), #selector(launchPinned(_:)))
            row.representedObject = path
            pinnedMenu.addItem(row)
        }
        if !store.state.pinnedApps.isEmpty { pinnedMenu.addItem(.separator()) }
        pinnedMenu.addItem(item("Pin an app…", #selector(addPinnedApp)))
        if !store.state.pinnedApps.isEmpty {
            let unpin = NSMenuItem(title: "Unpin", action: nil, keyEquivalent: "")
            let unpinMenu = NSMenu(title: "Unpin")
            for path in store.state.pinnedApps {
                let row = item(QuickActions.appName(for: path),
                               #selector(removePinned(_:)))
                row.representedObject = path
                unpinMenu.addItem(row)
            }
            unpin.submenu = unpinMenu
            pinnedMenu.addItem(unpin)
        }
        pinned.submenu = pinnedMenu
        menu.addItem(pinned)
        return menu
    }

    private func item(_ title: String, _ action: Selector) -> NSMenuItem {
        let result = NSMenuItem(title: title, action: action, keyEquivalent: "")
        result.target = self
        return result
    }

    private func header(_ title: String) -> NSMenuItem {
        let result = NSMenuItem(title: title, action: nil, keyEquivalent: "")
        result.isEnabled = false
        return result
    }

    // MARK: Actions

    @objc private func sayHello() { view.sayHello() }
    @objc private func comeHere() { view.comeHere() }
    @objc private func toggleFocus() { companion.toggleFocus() }

    @objc private func setSessionLength(_ sender: NSMenuItem) {
        guard let minutes = sender.representedObject as? Int else { return }
        companion.setWorkMinutes(minutes)
        store.flush()
    }

    @objc private func togglePaused() { view.togglePaused() }

    @objc private func toggleExploration() {
        view.toggleWindowExploration()
        store.mutate { $0.exploresWindows = self.view.exploresWindows }
        store.flush()
    }

    @objc private func setSpeed(_ sender: NSMenuItem) {
        guard let name = sender.representedObject as? String else { return }
        speedName = name
        store.mutate { $0.speedName = name }
        store.flush()
        switch name {
        case "Calm":    view.setPace(0.72, name: name)
        case "Playful": view.setPace(1.38, name: name)
        default:        view.setPace(1, name: name)
        }
    }

    @objc private func toggleWatchdog() {
        store.mutate { $0.watchdogEnabled.toggle() }
        store.flush()
        watch.enabled = store.state.watchdogEnabled
        say(SmokeyRemark(text: watch.enabled ? "Watching your Mac."
                                             : "I'll stop reporting.",
                         duration: 2.4))
    }

    @objc private func toggleCompanion() {
        store.mutate { $0.companionEnabled.toggle() }
        store.flush()
        companion.enabled = store.state.companionEnabled
        say(SmokeyRemark(text: companion.enabled ? "I'll remind you to rest."
                                                 : "No more nudges.",
                         duration: 2.4))
    }

    @objc private func captureScreenshot() { actions.captureScreenshot() }
    @objc private func revealDownloads() { actions.revealDownloads() }
    @objc private func toggleDarkMode() { actions.toggleDarkMode() }
    @objc private func sleepDisplay() { actions.sleepDisplay() }
    @objc private func lockScreen() { actions.lockScreen() }
    @objc private func emptyTrash() { actions.emptyTrash() }
    @objc private func clearClipboard() { actions.clearClipboardHistory() }
    @objc private func addPinnedApp() { actions.addPinnedApp() }

    @objc private func restoreClipboard(_ sender: NSMenuItem) {
        guard let entry = sender.representedObject as? String else { return }
        actions.restoreClipboard(entry)
    }

    @objc private func launchPinned(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        actions.launch(path)
    }

    @objc private func removePinned(_ sender: NSMenuItem) {
        guard let path = sender.representedObject as? String else { return }
        actions.removePinnedApp(path)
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
    }

    @objc private func showDiary() {
        let alert = NSAlert()
        alert.messageText = "Smokey's diary"
        alert.informativeText = personality.statsReport()
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func showAbout() {
        let alert = NSAlert()
        alert.messageText = "Smokey Pet 3.0"
        alert.informativeText =
            "A friendly offline desktop cat for macOS and Windows. Smokey walks, " +
            "naps, explores window edges, watches your Mac's battery, CPU, disk " +
            "and network, runs focus sessions, keeps a clipboard history, and " +
            "remembers you between launches.\n\nEverything stays on this machine: " +
            "no account, API, network calls, or telemetry."
        alert.addButton(withTitle: "OK")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }

    @objc private func quit() { NSApp.terminate(nil) }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        store.flush()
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
