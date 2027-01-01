import Foundation

/// The one line the watch face shows. It must never promise an alarm that isn't set.
public enum NapGlance: Codable, Sendable, Equatable {
    case ready
    /// The main alarm is set. `isLatest` means it may ring sooner.
    case alarm(at: Date, isLatest: Bool, since: Date)
    /// The main alarm stopped working or rang unanswered, and a backup is still to come.
    case backup(at: Date)
    /// Nothing is left to wake the user.
    case noAlarm(until: Date)

    public init(log: NapLog?, now: Date) {
        guard let log, !log.isEnded, now < log.plan.phoneBackup else {
            self = .ready
            return
        }
        if log.mainAlarmFailed {
            self = log.nextBackup(after: now).map { .backup(at: $0) } ?? .noAlarm(until: log.plan.phoneBackup)
        } else if log.wokenAt != nil {
            self = log.nextBackup(after: now).map { .backup(at: $0) } ?? .ready
        } else {
            self = .alarm(at: log.plan.latestWake, isLatest: log.plan.detectsSleep, since: log.start)
        }
    }

    /// When this stops being true by itself, in case the app can't update it.
    public var expires: Date? {
        switch self {
        case .ready: nil
        case .alarm(let date, _, _): date.addingTimeInterval(AlarmPlan.phoneBackupDelay)
        case .backup(let date): date.addingTimeInterval(60)
        case .noAlarm(let date): date
        }
    }

    public func shown(at date: Date) -> NapGlance {
        if let expires, date >= expires { .ready } else { self }
    }
}
