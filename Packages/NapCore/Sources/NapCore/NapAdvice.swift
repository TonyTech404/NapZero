import Foundation

/// Time asleep over the past 24 hours, from Apple Health or typed in by the user.
public struct RecentSleep: Codable, Sendable, Equatable {
    /// To the nearest half hour, because every sleep tracker only estimates.
    public let minutes: Int
    /// When the main sleep ended. For a typed answer, when it was typed.
    public let until: Date
    /// When the user last woke from a later sleep, such as a nap.
    public let napped: Date?
    public let isTyped: Bool

    private static let day: TimeInterval = 24 * 3600
    /// Shorter breaks than this are part of the same sleep, such as lying awake at night.
    static let longestBreak: TimeInterval = 3 * 3600
    static let typedLasts: TimeInterval = 12 * 3600

    public init(typed minutes: Int, at now: Date) {
        self.minutes = Self.rounded(Double(minutes))
        until = now
        napped = nil
        isTyped = true
    }

    /// Nil when there is no sleep in the past 24 hours.
    public init?(_ spans: [DateInterval], now: Date) {
        struct Sleep {
            var end: Date
            var asleep: TimeInterval
        }
        let window = DateInterval(start: now.addingTimeInterval(-Self.day), end: now)
        var sleeps: [Sleep] = []
        for span in spans.compactMap({ $0.intersection(with: window) }).sorted(by: { $0.start < $1.start }) {
            guard let last = sleeps.last, span.start.timeIntervalSince(last.end) < Self.longestBreak else {
                sleeps.append(Sleep(end: span.end, asleep: span.duration))
                continue
            }
            // Two apps can record the same night, so only the part after the last one counts.
            let added = max(0, span.end.timeIntervalSince(max(span.start, last.end)))
            sleeps[sleeps.count - 1] = Sleep(end: max(last.end, span.end), asleep: last.asleep + added)
        }
        guard let main = sleeps.max(by: { $0.asleep < $1.asleep }), main.asleep > 0 else { return nil }
        minutes = Self.rounded(sleeps.reduce(0) { $0 + $1.asleep } / 60)
        until = main.end
        napped = sleeps.last.flatMap { $0.end > main.end ? $0.end : nil }
        isTyped = false
    }

    /// After this, a full night starts to slip out of the 24 hours and would look too short.
    public var expires: Date {
        until.addingTimeInterval(isTyped ? Self.typedLasts : Self.day - Double(NapAdvice.enoughSleep) * 60)
    }

    /// Siesta naps after this moment belong to the same day.
    var dayBegan: Date { isTyped ? until.addingTimeInterval(-Self.typedLasts) : until }

    private static func rounded(_ minutes: Double) -> Int { Int((minutes / 30).rounded()) * 30 }
}

/// A nap worth suggesting today. This is all the watch gets to know about the user's sleep.
/// It never starts a nap and never changes an alarm.
public struct NapAdvice: Codable, Sendable, Equatable {
    /// The amount advised for adults. Using it as the point to suggest a nap is our own choice.
    public static let enoughSleep = 7 * 60
    static let reminderLead: TimeInterval = 5 * 60

    public let sleptMinutes: Int
    public let napMinutes: Int
    public let expires: Date

    /// The longest tested length that leaves time to fall asleep and wake up properly.
    /// Sources are in docs/RESEARCH.md. Nil when the break is too short to fall asleep.
    public static func napMinutes(forBreak minutes: Int) -> Int? {
        switch minutes {
        case 75...: 30
        case 40...: 20
        case 20...: 10
        default: nil
        }
    }

    /// Shortly before the next break, or nil if the advice is out of date by then.
    public func reminder(breakStart minuteOfDay: Int, now: Date, calendar: Calendar = .current) -> Date? {
        let date = Self.before(minuteOfDay, by: Self.reminderLead, now: now, calendar: calendar)
        return date.flatMap { $0.addingTimeInterval(Self.reminderLead) < expires ? $0 : nil }
    }

    /// When to read the sleep hours once more: an hour before the next break.
    public static func nextLook(breakStart minuteOfDay: Int, now: Date, calendar: Calendar = .current) -> Date? {
        before(minuteOfDay, by: 3600, now: now, calendar: calendar)
    }

    /// The next moment that is this long before a time of day, always in the future.
    private static func before(_ minuteOfDay: Int, by lead: TimeInterval, now: Date, calendar: Calendar) -> Date? {
        calendar.nextDate(
            after: now.addingTimeInterval(lead),
            matching: DateComponents(hour: minuteOfDay / 60, minute: minuteOfDay % 60), matchingPolicy: .nextTime
        )?.addingTimeInterval(-lead)
    }

    /// "5 h" or "5½ h".
    public static func hours(_ minutes: Int) -> String {
        let half = minutes % 60 >= 30 ? "½" : ""
        return "\(minutes < 60 && !half.isEmpty ? "" : "\(minutes / 60)")\(half) h"
    }
}

/// Should the user nap today?
public enum NapAnswer: Sendable, Equatable {
    case nap(NapAdvice)
    case sleptEnough
    case alreadyNapped
    case breakTooShort

    /// Nil when nothing is known about the past 24 hours.
    public init?(sleep: RecentSleep?, breakMinutes: Int, naps: [NapLog], now: Date) {
        guard let sleep, now < sleep.expires else { return nil }
        if sleep.minutes >= NapAdvice.enoughSleep {
            self = .sleptEnough
        } else if Self.hasNapped(naps, since: sleep.dayBegan) || sleep.napped != nil {
            self = .alreadyNapped
        } else if let nap = NapAdvice.napMinutes(forBreak: breakMinutes) {
            self = .nap(NapAdvice(sleptMinutes: sleep.minutes, napMinutes: nap, expires: sleep.expires))
        } else {
            self = .breakTooShort
        }
    }

    /// Only naps with real sleep count, not the ones where the user stayed awake.
    public static func hasNapped(_ naps: [NapLog], since date: Date) -> Bool {
        naps.contains { $0.measured != nil && ($0.wokenAt ?? .distantPast) > date }
    }
}
