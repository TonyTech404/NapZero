import Foundation

/// What the user asked for when they tapped Start.
public struct NapRequest: Codable, Sendable, Equatable {
    public var start: Date
    /// How long the user wants to be asleep.
    public var sleepGoal: TimeInterval
    /// When the user has to be back, if they set it.
    public var backBy: Date?
    /// Time kept free before `backBy` to get up.
    public var getUpTime: TimeInterval

    public init(start: Date, sleepGoal: TimeInterval, backBy: Date? = nil, getUpTime: TimeInterval = 5 * 60) {
        self.start = start
        self.sleepGoal = sleepGoal
        self.backBy = backBy
        self.getUpTime = getUpTime
    }

    /// A time picker only gives an hour and a minute, so this is the next time the clock shows them.
    public static func backBy(_ choice: Date, after now: Date, calendar: Calendar = .current) -> Date? {
        calendar.nextDate(
            after: now, matching: calendar.dateComponents([.hour, .minute], from: choice), matchingPolicy: .nextTime)
    }
}

public enum PlanError: Error, Equatable {
    case sleepGoalTooShort
    case notEnoughTime
}

public enum WakeReason: String, Codable, Sendable {
    /// The user has been asleep for as long as they asked.
    case sleepGoalReached
    /// The latest wake time arrived first.
    case latestWake
    /// watchOS is about to end our background time.
    case sessionEnding
}

/// Every alarm time for one nap. Fixed at the start and never moved later.
public struct AlarmPlan: Codable, Sendable, Equatable {
    /// Apple's limit for a smart alarm.
    public static let longestSession: TimeInterval = 30 * 60
    /// The last minute is kept free so the alarm always starts in time.
    public static let usableSession: TimeInterval = longestSession - 60
    /// How long before the earliest possible alarm the session starts.
    public static let sessionLead: TimeInterval = 2 * 60
    public static let watchBackupDelay: TimeInterval = 60
    public static let phoneBackupDelay: TimeInterval = 2 * 60
    public static let shortestNap: TimeInterval = 60

    public let request: NapRequest
    public let sessionStart: Date
    public let latestWake: Date
    /// False when the break is shorter than the nap, so there is nothing to work out.
    public let detectsSleep: Bool

    public var watchBackup: Date { latestWake.addingTimeInterval(Self.watchBackupDelay) }
    public var phoneBackup: Date { latestWake.addingTimeInterval(Self.phoneBackupDelay) }

    public init(_ request: NapRequest) throws {
        guard request.sleepGoal >= Self.shortestNap else { throw PlanError.sleepGoalTooShort }
        let earliestGoal = request.start.addingTimeInterval(request.sleepGoal)
        let deadline = request.backBy?.addingTimeInterval(-request.getUpTime)
        if let deadline, deadline < request.start.addingTimeInterval(Self.shortestNap) {
            throw PlanError.notEnoughTime
        }

        self.request = request
        if let deadline, deadline <= earliestGoal {
            detectsSleep = false
            sessionStart = max(request.start, deadline.addingTimeInterval(-Self.sessionLead))
            latestWake = deadline
        } else {
            detectsSleep = true
            sessionStart = max(request.start, earliestGoal.addingTimeInterval(-Self.sessionLead))
            let sessionLimit = sessionStart.addingTimeInterval(Self.usableSession)
            latestWake = min(deadline ?? sessionLimit, sessionLimit)
        }
    }

    public func wakeTime(asleepSince onset: Date?) -> Date {
        guard detectsSleep, let onset else { return latestWake }
        return min(onset.addingTimeInterval(request.sleepGoal), latestWake)
    }

    /// The reason to wake the user now, or nil to keep waiting.
    public func wakeReason(now: Date, asleepSince onset: Date?, sessionExpires: Date?) -> WakeReason? {
        if now >= latestWake { return .latestWake }
        if now >= wakeTime(asleepSince: onset) { return .sleepGoalReached }
        if let sessionExpires, now >= sessionExpires.addingTimeInterval(-60) { return .sessionEnding }
        return nil
    }
}
