import Foundation

extension NapLog {
    /// Minutes asleep and minutes it took, for naps worth counting: real ones where sleep was seen
    /// and the user didn't say it was wrong.
    var measured: (asleep: Double, toFallAsleep: Double)? {
        guard kind == .nap, answers.slept != .no, let timeAsleep, let asleepSince else { return nil }
        return (timeAsleep / 60, max(0, asleepSince.timeIntervalSince(start)) / 60)
    }
}

/// Averages over time, for the trend charts.
public struct NapStats: Sendable, Equatable {
    public struct Period: Sendable, Equatable, Identifiable {
        public let start: Date
        public let naps: Int
        public let minutesAsleep: Double
        public let minutesToFallAsleep: Double
        public var id: Date { start }
    }

    /// Oldest first. Periods without naps are left out.
    public let periods: [Period]
    public let naps: Int
    public let minutesAsleep: Double?
    public let minutesToFallAsleep: Double?

    /// One period for each `unit`, such as a day or a week, from `first` on.
    public init(_ logs: [NapLog], since first: Date, by unit: Calendar.Component, calendar: Calendar = .current) {
        let counted = logs.compactMap { log in log.measured.map { (start: log.start, nap: $0) } }
            .filter { $0.start >= first }
        func average(_ values: [Double]) -> Double? {
            values.isEmpty ? nil : values.reduce(0, +) / Double(values.count)
        }
        periods = Dictionary(grouping: counted) { calendar.dateInterval(of: unit, for: $0.start)?.start ?? $0.start }
            .map { start, naps in
                Period(
                    start: start, naps: naps.count,
                    minutesAsleep: average(naps.map(\.nap.asleep)) ?? 0,
                    minutesToFallAsleep: average(naps.map(\.nap.toFallAsleep)) ?? 0)
            }
            .sorted { $0.start < $1.start }
        naps = counted.count
        minutesAsleep = average(counted.map(\.nap.asleep))
        minutesToFallAsleep = average(counted.map(\.nap.toFallAsleep))
    }
}

/// Which nap length the user feels best after, from their own answers.
public struct BestLength: Sendable, Equatable {
    public struct Length: Sendable, Equatable, Identifiable {
        public let minutes: Int
        public fileprivate(set) var fresh = 0
        public fileprivate(set) var okay = 0
        public fileprivate(set) var groggy = 0
        public var id: Int { minutes }
        public var naps: Int { fresh + okay + groggy }
        /// 0 when always groggy, 2 when always fresh.
        var score: Double { Double(fresh * 2 + okay) / Double(max(1, naps)) }
    }

    public enum Answer: Sendable, Equatable {
        case notEnoughNaps
        case tooClose
        /// Shortest first. More than one when they are about as good and another length is clearly worse.
        case best(minutes: [Int])
    }

    /// A handful of naps proves little, so this asks for a few at each length and a clear gap.
    /// Both numbers are rules of thumb, not from a study.
    public static let napsNeeded = 3
    static let clearGap = 0.5

    /// Shortest first.
    public let lengths: [Length]
    public let answer: Answer

    /// Uses the time really slept, rounded to the nearest length the app offers.
    public init(_ logs: [NapLog]) {
        var found: [Int: Length] = [:]
        for log in logs {
            guard let asleep = log.measured?.asleep, let feeling = log.answers.feeling,
                let nearest = SavedBreak.sleepOptions.min(by: { abs(Double($0) - asleep) < abs(Double($1) - asleep) })
            else { continue }
            switch feeling {
            case .fresh: found[nearest, default: Length(minutes: nearest)].fresh += 1
            case .okay: found[nearest, default: Length(minutes: nearest)].okay += 1
            case .groggy: found[nearest, default: Length(minutes: nearest)].groggy += 1
            }
        }
        lengths = found.values.sorted { $0.minutes < $1.minutes }
        let ranked = lengths.filter { $0.naps >= Self.napsNeeded }.sorted { $0.score > $1.score }
        if ranked.count < 2 {
            answer = .notEnoughNaps
        } else {
            let good = ranked.filter { ranked[0].score - $0.score < Self.clearGap }
            answer = good.count == ranked.count ? .tooClose : .best(minutes: good.map(\.minutes).sorted())
        }
    }
}
