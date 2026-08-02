import Foundation

/// Picks what Smokey says and how warm he sounds. Lines are chosen from the
/// real state of the session rather than at random wherever possible.
final class Personality {
    private let store = SmokeyStore.shared
    private var recent: [String] = []
    private var sinceThought: Double = 0
    private var nextThoughtAt: Double = 45

    /// Grows while the user is present, decays overnight.
    var affection: Double { store.state.affection }

    // MARK: Launch

    func launchGreeting() -> SmokeyRemark {
        let store = SmokeyStore.shared
        let hour = Calendar.current.component(.hour, from: Date())
        let away = store.daysSinceLastSeen

        let text: String
        if store.isFirstEverLaunch {
            text = "Hi! I'm Smokey."
        } else if away >= 2 {
            text = "You were gone \(away) days!"
        } else if hour < 5 {
            text = "Still up? I'll keep watch."
        } else if hour < 11 {
            text = "Morning. Session \(store.state.launches)."
        } else if hour >= 21 {
            text = "Evening shift, then."
        } else {
            text = greetingByAffection()
        }
        return SmokeyRemark(text: text, duration: 3.4)
    }

    private func greetingByAffection() -> String {
        switch affection {
        case ..<0.3:  return "Oh. Hello."
        case ..<0.7:  return "Hey, you're back."
        default:      return "There you are! Missed you."
        }
    }

    // MARK: Petting

    func registerPet() -> SmokeyRemark {
        store.mutate {
            $0.pets += 1
            $0.affection = min(1, $0.affection + 0.03)
        }
        let lines: [String]
        switch affection {
        case ..<0.4:  lines = ["Mrrp?", "Boop.", "Careful."]
        case ..<0.8:  lines = ["Purr.", "That's nice.", "Again?"]
        default:      lines = ["Purrrrr.", "Best human.", "I like you a lot."]
        }
        return SmokeyRemark(text: pick(lines), duration: 1.8)
    }

    // MARK: Ambient thoughts

    /// Returns a remark roughly once a minute, weighted toward whatever is
    /// actually happening: focus timer, idle time, habits, milestones.
    func ambientThought(_ dt: Double, companion: WorkCompanion) -> SmokeyRemark? {
        sinceThought += dt
        // Affection decays slowly so an ignored cat cools off.
        store.mutate { $0.affection = max(0, $0.affection - dt / 36_000) }

        guard sinceThought >= nextThoughtAt else { return nil }
        sinceThought = 0
        nextThoughtAt = Double.random(in: 55...140)

        var candidates: [String] = []

        if companion.userIsIdle {
            candidates += ["I'll nap till you're back.", "Guarding the desk.",
                           "Zzz."]
        } else if companion.focusIntensity > 0.8 {
            candidates += ["You're deep in it.", "Nice run so far.",
                           "Don't forget water."]
        }

        if !companion.frontAppName.isEmpty && !companion.userIsIdle {
            candidates.append("\(companion.frontAppName) again, huh?")
        }

        if let start = store.state.habitualStartHour {
            let hour = Calendar.current.component(.hour, from: Date())
            if hour < start {
                candidates.append("Early today — you usually start at \(start).")
            } else if hour > start + 10 {
                candidates.append("Long day. You started around \(start).")
            }
        }

        if store.state.focusSessionsFinished > 0 {
            candidates.append("\(store.state.focusSessionsFinished) focus sessions with me.")
        }
        if store.state.pets >= 25 {
            candidates.append("\(store.state.pets) pets and counting.")
        }

        candidates += ["Mrrp?", "Nice window!", "What are we making?",
                       "Tiny break?", "You're doing great."]

        return SmokeyRemark(text: pick(candidates), duration: 3.0)
    }

    // MARK: Report

    func statsReport() -> String {
        let state = store.state
        let hours = Int(state.secondsAwake / 3600)
        let minutes = Int(state.secondsAwake / 60) % 60
        var lines = [
            "Sessions together: \(state.launches)",
            "Time awake with you: \(hours)h \(minutes)m",
            "Pets received: \(state.pets)",
            "Naps taken: \(state.naps)",
            "Focus sessions finished: \(state.focusSessionsFinished)",
            "Affection: \(Int((affection * 100).rounded()))%"
        ]
        if let start = state.habitualStartHour {
            lines.append("You usually start around \(start):00")
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Helpers

    /// Avoids repeating any of the last few lines.
    private func pick(_ options: [String]) -> String {
        let fresh = options.filter { !recent.contains($0) }
        let chosen = (fresh.isEmpty ? options : fresh).randomElement()!
        recent.append(chosen)
        if recent.count > 5 { recent.removeFirst() }
        return chosen
    }
}
