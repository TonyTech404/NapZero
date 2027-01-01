import Foundation
import NapCore
import Observation

/// The two choices on the first screen. Siri and the Action button start with the same ones,
/// so a nap can never ignore a Back by time the user has set.
@MainActor @Observable
final class NapSetup {
    static let shared = NapSetup()
    private static let sleepKey = "sleepMinutes"
    private static let backByKey = "backBy"
    private static let breaksKey = "breaks"

    var sleepMinutes: Int {
        didSet { UserDefaults.standard.set(sleepMinutes, forKey: Self.sleepKey) }
    }

    private var savedBackBy: Date? {
        didSet { UserDefaults.standard.set(savedBackBy, forKey: Self.backByKey) }
    }

    /// Breaks the user saved on their iPhone.
    private(set) var breaks: [SavedBreak]

    /// What the iPhone suggests after a short sleep. Never saved here, and it never changes the nap by itself.
    private var received: NapAdvice?

    private init() {
        let defaults = UserDefaults.standard
        sleepMinutes = defaults.object(forKey: Self.sleepKey) as? Int ?? 20
        savedBackBy = defaults.object(forKey: Self.backByKey) as? Date
        breaks = defaults.data(forKey: Self.breaksKey).flatMap(SavedBreak.list) ?? []
    }

    /// Nil once it has passed.
    var backBy: Date? { savedBackBy.flatMap { $0 > .now ? $0 : nil } }

    /// The picker only sets a time of day, so this takes the next time the clock shows it.
    func setBackBy(_ choice: Date?) {
        savedBackBy = choice.flatMap {
            Calendar.current.nextDate(
                after: .now, matching: Calendar.current.dateComponents([.hour, .minute], from: $0),
                matchingPolicy: .nextTime)
        }
    }

    func use(_ saved: SavedBreak) {
        sleepMinutes = saved.sleepMinutes
        savedBackBy = saved.backBy(from: .now)
    }

    func advice(at now: Date) -> NapAdvice? { received.flatMap { now < $0.expires ? $0 : nil } }

    func use(_ advice: NapAdvice) { sleepMinutes = advice.napMinutes }

    /// Nil when there is nothing to suggest.
    func receive(advice data: Data?) {
        received = data.flatMap { try? JSONDecoder().decode(NapAdvice.self, from: $0) }
    }

    func receive(breaks data: Data) {
        guard let list = SavedBreak.list(from: data) else { return }
        breaks = list
        UserDefaults.standard.set(data, forKey: Self.breaksKey)
    }
}
