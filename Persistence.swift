import Foundation

/// Everything Smokey remembers between launches. Plain JSON in Application
/// Support so it stays inspectable and needs no entitlements.
struct SmokeyState: Codable {
    var speedName = "Normal"
    var exploresWindows = true
    var watchdogEnabled = true
    var companionEnabled = true

    var launches = 0
    var secondsAwake: Double = 0
    var pets = 0
    var naps = 0
    var focusSessionsFinished = 0

    /// 0...1. Grows when petted, decays slowly while ignored.
    var affection: Double = 0.35
    /// Hours of the day the user has actually been at the machine.
    var activeHours = [Int](repeating: 0, count: 24)

    var workMinutes = 25
    var breakMinutes = 5
    var pinnedApps: [String] = []

    var lastSeen = Date.distantPast

    /// Most common working hour, once there is enough signal to mean anything.
    var habitualStartHour: Int? {
        let total = activeHours.reduce(0, +)
        guard total >= 60 else { return nil }
        // The first hour of the day that carries a real share of the activity.
        return activeHours.enumerated()
            .filter { $0.element >= total / 12 }
            .map(\.offset)
            .min()
    }
}

final class SmokeyStore {
    static let shared = SmokeyStore()

    private(set) var state: SmokeyState
    private let url: URL
    private var dirty = false
    private var sinceFlush: Double = 0

    private init() {
        let base = FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Smokey", isDirectory: true)
        try? FileManager.default.createDirectory(at: base,
                                                 withIntermediateDirectories: true)
        url = base.appendingPathComponent("state.json")

        if let data = try? Data(contentsOf: url),
           let decoded = try? JSONDecoder().decode(SmokeyState.self, from: data) {
            state = decoded
        } else {
            state = SmokeyState()
        }
    }

    /// Returns true the first time Smokey ever runs on this machine.
    var isFirstEverLaunch: Bool { state.launches <= 1 }

    var daysSinceLastSeen: Int {
        guard state.lastSeen > .distantPast else { return 0 }
        return max(0, Calendar.current.dateComponents([.day],
                                                      from: state.lastSeen,
                                                      to: Date()).day ?? 0)
    }

    func mutate(_ change: (inout SmokeyState) -> Void) {
        change(&state)
        dirty = true
    }

    /// Called from the frame timer; writes at most once every few seconds.
    func tick(_ dt: Double) {
        sinceFlush += dt
        if dirty && sinceFlush >= 5 {
            sinceFlush = 0
            flush()
        }
    }

    func flush() {
        dirty = false
        state.lastSeen = Date()
        guard let data = try? JSONEncoder().encode(state) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
