import Foundation
import IOKit.ps
import Network

/// Polls local machine health. No network calls, no entitlements: battery from
/// IOKit, CPU from mach host statistics, disk from URL resource values, and
/// link state from NWPathMonitor.
final class SystemWatch {
    var onRemark: ((SmokeyRemark) -> Void)?
    var enabled = true

    private var sincePoll: Double = 999          // poll immediately on launch
    private let interval: Double = 20

    private var lastTicks: (busy: UInt64, total: UInt64)?
    private var sustainedBusySeconds: Double = 0

    private var wasCharging: Bool?
    private var hadLink = true
    private var linkKnown = false
    private let monitor = NWPathMonitor()
    private let monitorQueue = DispatchQueue(label: "local.smokey.net")

    /// Key -> seconds remaining before that warning may repeat.
    private var cooldowns: [String: Double] = [:]

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            guard let self else { return }
            let up = path.status == .satisfied
            DispatchQueue.main.async {
                defer { self.hadLink = up; self.linkKnown = true }
                guard self.enabled, self.linkKnown, up != self.hadLink else { return }
                if up {
                    self.say("Back online.", key: "link", cooldown: 60)
                } else {
                    self.say("Network just dropped.", key: "link",
                             cooldown: 60, urgent: true)
                }
            }
        }
        monitor.start(queue: monitorQueue)
    }

    deinit { monitor.cancel() }

    func advance(_ dt: Double) {
        for (key, value) in cooldowns {
            let left = value - dt
            if left <= 0 { cooldowns.removeValue(forKey: key) }
            else { cooldowns[key] = left }
        }

        sincePoll += dt
        guard sincePoll >= interval else { return }
        let elapsed = sincePoll
        sincePoll = 0
        guard enabled else { return }

        checkBattery()
        checkCPU(elapsed)
        checkDisk()
    }

    /// Human-readable snapshot for the menu, regardless of warning cooldowns.
    func statusSummary() -> String {
        var parts: [String] = []
        if let battery = readBattery() {
            parts.append("Battery \(battery.percent)%" +
                         (battery.charging ? " (charging)" : ""))
        }
        if let free = freeDiskGB() {
            parts.append(String(format: "Disk %.0f GB free", free))
        }
        parts.append("Link " + (hadLink ? "up" : "down"))
        return parts.joined(separator: " · ")
    }

    // MARK: Battery

    private struct Battery { var percent: Int; var charging: Bool }

    private func readBattery() -> Battery? {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue()
                  as? [CFTypeRef] else { return nil }

        for source in list {
            guard let description = IOPSGetPowerSourceDescription(snapshot, source)?
                    .takeUnretainedValue() as? [String: Any],
                  let current = description[kIOPSCurrentCapacityKey] as? Int,
                  let max = description[kIOPSMaxCapacityKey] as? Int,
                  max > 0 else { continue }
            let state = description[kIOPSPowerSourceStateKey] as? String
            return Battery(percent: Int((Double(current) / Double(max) * 100).rounded()),
                           charging: state == kIOPSACPowerValue)
        }
        return nil
    }

    private func checkBattery() {
        guard let battery = readBattery() else { return }

        if let was = wasCharging, was != battery.charging {
            say(battery.charging ? "Plugged in — good." : "On battery now.",
                key: "power", cooldown: 90)
        }
        wasCharging = battery.charging

        guard !battery.charging else { return }
        if battery.percent <= 10 {
            say("Battery \(battery.percent)%. Plug me in!",
                key: "battery-critical", cooldown: 300, urgent: true)
        } else if battery.percent <= 20 {
            say("Battery is down to \(battery.percent)%.",
                key: "battery-low", cooldown: 900)
        }
    }

    // MARK: CPU

    private func busyFraction() -> Double? {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(
            MemoryLayout<host_cpu_load_info_data_t>.size / MemoryLayout<integer_t>.size)
        let result = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }

        let user = UInt64(info.cpu_ticks.0)
        let system = UInt64(info.cpu_ticks.1)
        let idle = UInt64(info.cpu_ticks.2)
        let nice = UInt64(info.cpu_ticks.3)
        let busy = user &+ system &+ nice
        let total = busy &+ idle

        defer { lastTicks = (busy, total) }
        guard let previous = lastTicks,
              total > previous.total else { return nil }
        let dBusy = Double(busy &- previous.busy)
        let dTotal = Double(total &- previous.total)
        return dTotal > 0 ? dBusy / dTotal : nil
    }

    private func checkCPU(_ elapsed: Double) {
        guard let fraction = busyFraction() else { return }
        // One spike is noise. Only speak up when the machine stays pinned.
        if fraction > 0.85 {
            sustainedBusySeconds += elapsed
        } else {
            sustainedBusySeconds = 0
        }
        if sustainedBusySeconds >= 60 {
            sustainedBusySeconds = 0
            let percent = Int((fraction * 100).rounded())
            say("CPU has been at \(percent)% for a while.",
                key: "cpu", cooldown: 600, urgent: true)
        }
    }

    // MARK: Disk

    private func freeDiskGB() -> Double? {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        guard let values = try? url.resourceValues(
                forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let bytes = values.volumeAvailableCapacityForImportantUsage
        else { return nil }
        return Double(bytes) / 1_000_000_000
    }

    private func checkDisk() {
        guard let free = freeDiskGB() else { return }
        if free < 5 {
            say(String(format: "Only %.1f GB of disk left.", free),
                key: "disk-critical", cooldown: 1800, urgent: true)
        } else if free < 15 {
            say(String(format: "Disk is getting tight: %.0f GB.", free),
                key: "disk-low", cooldown: 3600)
        }
    }

    // MARK: Helpers

    private func say(_ text: String, key: String, cooldown: Double,
                     urgent: Bool = false) {
        guard cooldowns[key] == nil else { return }
        cooldowns[key] = cooldown
        onRemark?(SmokeyRemark(text: text, duration: urgent ? 5.0 : 3.6,
                               urgent: urgent))
    }
}
