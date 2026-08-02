import Cocoa

/// Tracks how long the user has actually been at the keyboard and runs an
/// optional focus timer. Everything derives from the HID idle clock, so no
/// accessibility or input-monitoring permission is required.
final class WorkCompanion {
    enum Phase {
        case off
        case working(remaining: Double)
        case resting(remaining: Double)
    }

    var onRemark: ((SmokeyRemark) -> Void)?
    var enabled = true

    private(set) var phase: Phase = .off
    /// True once the machine has been untouched for a couple of minutes.
    private(set) var userIsIdle = false
    /// 0...1, how deep the current uninterrupted stretch of work is.
    private(set) var focusIntensity: Double = 0

    private var continuousActive: Double = 0
    private var continuousIdle: Double = 0
    private var sinceHabitLog: Double = 0
    private var stretchNudgeAt: Double = 50 * 60
    private var lastFrontApp = ""
    private var frontAppPoll: Double = 0

    private let store = SmokeyStore.shared

    var isRunning: Bool {
        if case .off = phase { return false }
        return true
    }

    /// Menu-friendly one-liner.
    func statusSummary() -> String {
        switch phase {
        case .off:
            let minutes = Int(continuousActive / 60)
            return minutes > 0 ? "At the desk \(minutes) min" : "Idle"
        case .working(let remaining):
            return "Focus \(clock(remaining)) left"
        case .resting(let remaining):
            return "Break \(clock(remaining)) left"
        }
    }

    private func clock(_ seconds: Double) -> String {
        let total = Int(max(0, seconds).rounded())
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    // MARK: Focus timer

    func startFocus() {
        phase = .working(remaining: Double(store.state.workMinutes) * 60)
        onRemark?(SmokeyRemark(
            text: "\(store.state.workMinutes) min focus — go.", duration: 3.0))
    }

    func stopFocus() {
        guard isRunning else { return }
        phase = .off
        onRemark?(SmokeyRemark(text: "Timer stopped.", duration: 2.4))
    }

    func toggleFocus() {
        isRunning ? stopFocus() : startFocus()
    }

    func setWorkMinutes(_ minutes: Int) {
        store.mutate { $0.workMinutes = minutes }
        if case .working = phase { startFocus() }
    }

    // MARK: Frame update

    func advance(_ dt: Double) {
        let idleSeconds = CGEventSource.secondsSinceLastEventType(
            .hidSystemState, eventType: .init(rawValue: ~0)!)

        if idleSeconds > 1.5 {
            continuousIdle += dt
            continuousActive = 0
        } else {
            continuousActive += dt
            continuousIdle = 0
        }

        let wasIdle = userIsIdle
        userIsIdle = continuousIdle > 120
        if userIsIdle && !wasIdle {
            stretchNudgeAt = 50 * 60          // desk time resets after a real break
            focusIntensity = 0
        }

        focusIntensity = userIsIdle
            ? max(0, focusIntensity - dt / 30)
            : min(1, continuousActive / (25 * 60))

        logHabit(dt)
        watchFrontApp(dt)
        guard enabled else { return }
        advanceTimer(dt)
        nudgeForStretch()
    }

    private func advanceTimer(_ dt: Double) {
        switch phase {
        case .off:
            break
        case .working(let remaining):
            let left = remaining - dt
            if left <= 0 {
                store.mutate { $0.focusSessionsFinished += 1 }
                phase = .resting(remaining: Double(store.state.breakMinutes) * 60)
                onRemark?(SmokeyRemark(
                    text: "Session done. Break time!", duration: 5.0, urgent: true))
            } else {
                phase = .working(remaining: left)
            }
        case .resting(let remaining):
            let left = remaining - dt
            if left <= 0 {
                phase = .off
                onRemark?(SmokeyRemark(text: "Break over. Ready?",
                                       duration: 4.4, urgent: true))
            } else {
                phase = .resting(remaining: left)
            }
        }
    }

    /// Independent of the focus timer: a plain "you have not moved in an hour".
    private func nudgeForStretch() {
        guard !isRunning, continuousActive >= stretchNudgeAt else { return }
        stretchNudgeAt += 30 * 60
        let minutes = Int(continuousActive / 60)
        onRemark?(SmokeyRemark(text: "\(minutes) min straight. Stretch?",
                               duration: 4.6, urgent: true))
    }

    private func logHabit(_ dt: Double) {
        guard !userIsIdle else { return }
        sinceHabitLog += dt
        guard sinceHabitLog >= 60 else { return }
        sinceHabitLog = 0
        let hour = Calendar.current.component(.hour, from: Date())
        store.mutate { $0.activeHours[hour] += 1 }
    }

    private func watchFrontApp(_ dt: Double) {
        frontAppPoll += dt
        guard frontAppPoll >= 4 else { return }
        frontAppPoll = 0
        let name = NSWorkspace.shared.frontmostApplication?.localizedName ?? ""
        guard !name.isEmpty else { return }
        lastFrontApp = name
    }

    var frontAppName: String { lastFrontApp }
}
