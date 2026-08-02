import Cocoa

/// Small desktop chores Smokey can run on request. Clipboard history lives in
/// memory only — it is never written to disk.
final class QuickActions {
    private(set) var clipboard: [String] = []
    private let clipboardLimit = 12
    private var lastChangeCount = NSPasteboard.general.changeCount
    private var sincePoll: Double = 0
    /// Set while Smokey pastes back, so the restored entry is not re-recorded.
    private var selfCopy = false

    var onRemark: ((SmokeyRemark) -> Void)?

    // MARK: Clipboard history

    func advance(_ dt: Double) {
        sincePoll += dt
        guard sincePoll >= 1 else { return }
        sincePoll = 0

        let pasteboard = NSPasteboard.general
        guard pasteboard.changeCount != lastChangeCount else { return }
        lastChangeCount = pasteboard.changeCount

        if selfCopy {
            selfCopy = false
            return
        }
        guard let text = pasteboard.string(forType: .string) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        clipboard.removeAll { $0 == trimmed }
        clipboard.insert(trimmed, at: 0)
        if clipboard.count > clipboardLimit { clipboard.removeLast() }
    }

    func restoreClipboard(_ entry: String) {
        selfCopy = true
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(entry, forType: .string)
        onRemark?(SmokeyRemark(text: "Copied that back.", duration: 2.2))
    }

    func clearClipboardHistory() {
        clipboard.removeAll()
        onRemark?(SmokeyRemark(text: "History cleared.", duration: 2.0))
    }

    /// A single line, short enough for a menu item.
    static func label(for entry: String) -> String {
        let flat = entry.replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\t", with: " ")
        let squeezed = flat.split(separator: " ").joined(separator: " ")
        return squeezed.count > 46
            ? String(squeezed.prefix(45)) + "…"
            : squeezed
    }

    // MARK: Chores

    func captureScreenshot() {
        // Interactive selection; the file lands wherever screencapture is
        // configured to put it, same as the system shortcut.
        run("/usr/sbin/screencapture", ["-i", "-c"])
        onRemark?(SmokeyRemark(text: "Drag a region — it goes to the clipboard.",
                               duration: 3.4))
    }

    func sleepDisplay() {
        run("/usr/bin/pmset", ["displaysleepnow"])
    }

    func lockScreen() {
        runAppleScript("""
        tell application "System Events" to keystroke "q" \
        using {control down, command down}
        """)
    }

    func toggleDarkMode() {
        let ok = runAppleScript("""
        tell application "System Events" to tell appearance preferences \
        to set dark mode to not dark mode
        """)
        onRemark?(SmokeyRemark(
            text: ok ? "Flipped the appearance." : "macOS blocked that one.",
            duration: 3.0))
    }

    func revealDownloads() {
        let url = FileManager.default.urls(for: .downloadsDirectory,
                                           in: .userDomainMask)[0]
        NSWorkspace.shared.open(url)
    }

    /// Permanently deletes the contents of ~/.Trash. Always confirmed first.
    func emptyTrash() {
        let trash = FileManager.default.urls(for: .trashDirectory,
                                             in: .userDomainMask)[0]
        let items = (try? FileManager.default.contentsOfDirectory(
            at: trash, includingPropertiesForKeys: nil)) ?? []

        guard !items.isEmpty else {
            onRemark?(SmokeyRemark(text: "Trash is already empty.", duration: 2.4))
            return
        }

        let alert = NSAlert()
        alert.alertStyle = .critical
        alert.messageText = "Permanently erase \(items.count) item" +
            (items.count == 1 ? "?" : "s?")
        alert.informativeText =
            "Everything in the Trash will be deleted immediately. " +
            "This cannot be undone."
        alert.addButton(withTitle: "Empty Trash")
        alert.addButton(withTitle: "Cancel")
        NSApp.activate(ignoringOtherApps: true)
        guard alert.runModal() == .alertFirstButtonReturn else { return }

        var failed = 0
        for item in items {
            do { try FileManager.default.removeItem(at: item) }
            catch { failed += 1 }
        }
        onRemark?(SmokeyRemark(
            text: failed == 0 ? "Trash emptied." : "\(failed) item(s) wouldn't go.",
            duration: 3.0))
    }

    // MARK: Pinned apps

    func launch(_ path: String) {
        let url = URL(fileURLWithPath: path)
        guard FileManager.default.fileExists(atPath: path) else {
            onRemark?(SmokeyRemark(text: "That app moved.", duration: 2.6))
            return
        }
        NSWorkspace.shared.openApplication(at: url,
                                           configuration: .init()) { _, _ in }
    }

    func addPinnedApp() {
        let panel = NSOpenPanel()
        panel.title = "Pin an app for Smokey"
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = false
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }

        SmokeyStore.shared.mutate { state in
            if !state.pinnedApps.contains(url.path) {
                state.pinnedApps.append(url.path)
            }
        }
        SmokeyStore.shared.flush()
        onRemark?(SmokeyRemark(
            text: "Pinned \(url.deletingPathExtension().lastPathComponent).",
            duration: 2.8))
    }

    func removePinnedApp(_ path: String) {
        SmokeyStore.shared.mutate { $0.pinnedApps.removeAll { $0 == path } }
        SmokeyStore.shared.flush()
    }

    static func appName(for path: String) -> String {
        URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
    }

    // MARK: Shell helpers

    private func run(_ launchPath: String, _ arguments: [String]) {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: launchPath)
        task.arguments = arguments
        try? task.run()
    }

    @discardableResult
    private func runAppleScript(_ source: String) -> Bool {
        var error: NSDictionary?
        NSAppleScript(source: source)?.executeAndReturnError(&error)
        return error == nil
    }
}
