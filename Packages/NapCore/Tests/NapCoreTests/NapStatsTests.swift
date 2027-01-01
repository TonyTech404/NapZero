import Foundation
import Testing

@testable import NapCore

private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)
private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = .gmt
    return calendar
}()

/// A finished nap: `asleep` minutes of sleep after 10 minutes awake.
private func nap(
    day: Double = 0, asleep: Double?, _ feeling: NapLog.Answers.Feeling? = nil, slept: NapLog.Answers.Slept? = nil,
    kind: NapLog.Kind = .nap
) throws -> NapLog {
    let begin = start + day * 86_400
    var log = NapLog(
        device: "", systemVersion: "", plan: try AlarmPlan(NapRequest(start: begin, sleepGoal: 1200)), kind: kind)
    if let asleep {
        log.estimate = .asleep(since: 600, confidence: .medium)
        log.wokenAt = begin + 600 + asleep * 60
    } else {
        log.wokenAt = begin + 1800
    }
    log.wakeReason = .sleepGoalReached
    log.answers = .init(slept: slept, feeling: feeling)
    return log
}

@Suite struct NapStatsTests {
    @Test func averagesEachPeriod() throws {
        let logs = [try nap(asleep: 20), try nap(asleep: 10), try nap(day: 3, asleep: 30)]
        let stats = NapStats(logs, since: start - 1, by: .day, calendar: utc)
        #expect(stats.periods.map(\.minutesAsleep) == [15, 30])
        #expect(stats.periods.map(\.naps) == [2, 1])
        #expect(stats.minutesAsleep == 20)
        #expect(stats.minutesToFallAsleep == 10)
    }

    @Test func leavesOutWhatWasNotRealSleep() throws {
        let logs = [
            try nap(asleep: nil), try nap(asleep: 20, slept: .no), try nap(asleep: 20, kind: .demo),
            try nap(asleep: 2, kind: .alarmTest), try nap(day: -40, asleep: 20),
        ]
        let stats = NapStats(logs, since: start - 86_400, by: .day, calendar: utc)
        #expect(stats.naps == 0)
        #expect(stats.minutesAsleep == nil)
    }
}

@Suite struct BestLengthTests {
    private func naps(_ asleep: Double, _ feelings: [NapLog.Answers.Feeling]) throws -> [NapLog] {
        try feelings.map { try nap(asleep: asleep, $0) }
    }

    @Test func findsAClearWinner() throws {
        let best = BestLength(try naps(19, [.fresh, .fresh, .okay]) + naps(31, [.groggy, .groggy, .okay]))
        #expect(best.answer == .best(minutes: [20]))
        #expect(best.lengths.map(\.minutes) == [20, 30])
        #expect(best.lengths.first?.fresh == 2)
    }

    @Test func needsThreeNapsAtTwoLengths() throws {
        #expect(BestLength([]).answer == .notEnoughNaps)
        #expect(BestLength(try naps(20, [.fresh, .fresh, .fresh, .fresh])).answer == .notEnoughNaps)
        #expect(
            BestLength(try naps(20, [.fresh, .fresh, .fresh]) + naps(30, [.groggy, .groggy])).answer == .notEnoughNaps)
    }

    @Test func doesNotCallASmallGapAWin() throws {
        let best = BestLength(try naps(20, [.fresh, .fresh, .okay]) + naps(30, [.fresh, .okay, .okay]))
        #expect(best.answer == .tooClose)
    }

    @Test func namesEveryLengthThatIsAboutAsGood() throws {
        let logs =
            try naps(20, [.fresh, .fresh, .okay]) + naps(15, [.fresh, .fresh, .fresh])
            + naps(30, [.groggy, .groggy, .okay])
        #expect(BestLength(logs).answer == .best(minutes: [15, 20]))
    }

    @Test func ignoresNapsTheUserSaysWereNotSleep() throws {
        let wrong = try (0..<3).map { _ in try nap(asleep: 45, .fresh, slept: .no) }
        #expect(BestLength(wrong).lengths.isEmpty)
    }
}

@Suite struct NapExportTests {
    @Test func writesOneRowPerRealNap() throws {
        let logs = [
            try nap(day: 1, asleep: nil, slept: .unsure), try nap(asleep: 20, .fresh), try nap(asleep: 20, kind: .demo),
        ]
        let rows = NapExport.csv(logs, timeZone: .gmt).split(separator: "\r\n").map(String.init)
        #expect(rows.count == 3)
        #expect(rows[0].hasPrefix("Date,Lay down,Fell asleep (about)"))
        #expect(rows[1] == "2026-05-09,06:13,06:23,06:43,20,10,20,,Alarm,,Fresh")
        #expect(rows[2] == "2026-05-10,06:13,,06:43,,,20,,Alarm,Unsure,")
    }

    @Test func hasAHeaderWithoutNaps() { #expect(NapExport.csv([]).split(separator: "\r\n").count == 1) }
}

@Suite struct SavedBreakTests {
    @Test func saysHowLongIsLeftToFallAsleep() {
        // 45 minutes, less 5 to get up and 20 asleep.
        #expect(SavedBreak(name: "Lunch", sleepMinutes: 20, breakMinutes: 45).minutesToFallAsleep == 20)
        // Apple's time limit, not the break, decides here.
        #expect(SavedBreak(name: "Long", sleepMinutes: 20, breakMinutes: 120).minutesToFallAsleep == 27)
        #expect(SavedBreak(name: "Short", sleepMinutes: 20, breakMinutes: 25).minutesToFallAsleep == nil)
        #expect(SavedBreak(name: "Impossible", sleepMinutes: 90, breakMinutes: 15).minutesToFallAsleep == nil)
    }

    @Test func survivesTheTripToTheWatch() throws {
        let list = [SavedBreak(name: "Lunch ☕️", sleepMinutes: 20, breakMinutes: 45)]
        #expect(SavedBreak.list(from: try #require(SavedBreak.data(from: list))) == list)
        #expect(SavedBreak.list(from: Data("no".utf8)) == nil)
    }
}
