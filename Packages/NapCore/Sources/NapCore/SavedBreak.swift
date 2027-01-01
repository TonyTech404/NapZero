import Foundation

/// A break the user takes often, such as "Lunch, 45 min, sleep 20".
public struct SavedBreak: Codable, Sendable, Equatable, Identifiable {
    /// Lengths offered in the app, in minutes.
    public static let sleepOptions = [10, 15, 20, 25, 30, 45, 60, 90]
    public static let breakOptions = Array(stride(from: 15, through: 120, by: 5))
    public static let longestName = 20

    public var id: UUID
    public var name: String
    public var sleepMinutes: Int
    /// From lying down to being back.
    public var breakMinutes: Int

    public init(id: UUID = UUID(), name: String, sleepMinutes: Int, breakMinutes: Int) {
        self.id = id
        self.name = name
        self.sleepMinutes = sleepMinutes
        self.breakMinutes = breakMinutes
    }

    public func backBy(from start: Date) -> Date { start.addingTimeInterval(Double(breakMinutes) * 60) }

    /// Time left to fall asleep and still get the full nap. Nil when the alarm will ring at a fixed time instead.
    public var minutesToFallAsleep: Int? {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        let request = NapRequest(start: start, sleepGoal: Double(sleepMinutes) * 60, backBy: backBy(from: start))
        guard let plan = try? AlarmPlan(request), plan.detectsSleep else { return nil }
        return Int((plan.latestWake.timeIntervalSince(start) - request.sleepGoal) / 60)
    }

    public static func data(from list: [SavedBreak]) -> Data? { try? JSONEncoder().encode(list) }
    public static func list(from data: Data) -> [SavedBreak]? {
        try? JSONDecoder().decode([SavedBreak].self, from: data)
    }
}
