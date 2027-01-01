import Foundation
import Testing

@testable import NapCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func minute(_ value: Double) -> Date { start.addingTimeInterval(value * 60) }
private func plan(goal: Double = 20, backBy: Double?) throws -> AlarmPlan {
    try AlarmPlan(NapRequest(start: start, sleepGoal: goal * 60, backBy: backBy.map(minute)))
}

@Suite struct BreakTimelineTests {
    @Test func plannedNapEndsAtTheLatestAlarm() throws {
        let bar = BreakTimeline(plan: try plan(backBy: 40))
        #expect(bar.fallsAsleep == 15.0 / 40)
        #expect(bar.alarm == 35.0 / 40)
        #expect(bar.latestAlarm == 35.0 / 40)
    }

    @Test func breakTooShortToWaitForSleepIsAllBlock() throws {
        let bar = BreakTimeline(plan: try plan(backBy: 20))
        #expect(bar.fallsAsleep == 0)
        #expect(bar.alarm == 15.0 / 20)
    }

    @Test func withoutBackByTheBarEndsAtTheLatestAlarm() throws {
        let bar = BreakTimeline(plan: try plan(backBy: nil))
        #expect(bar.latestAlarm == 1)
        #expect(bar.alarm == 1)
    }

    @Test func finishedNapShowsWhatHappened() throws {
        var log = NapLog(device: "test", systemVersion: "26", plan: try plan(backBy: 40))
        log.estimate = .asleep(since: 12 * 60, confidence: .medium)
        log.wokenAt = minute(32)
        let bar = BreakTimeline(log: log)
        #expect(bar.fallsAsleep == 12.0 / 40)
        #expect(bar.alarm == 32.0 / 40)
        #expect(bar.latestAlarm == 35.0 / 40)
    }

    @Test func napWithoutSleepHasNoBlock() throws {
        var log = NapLog(device: "test", systemVersion: "26", plan: try plan(backBy: 40))
        log.estimate = .awake
        log.wokenAt = minute(35)
        #expect(BreakTimeline(log: log).fallsAsleep == nil)
    }

    @Test func nothingIsDrawnOutsideTheBar() throws {
        var log = NapLog(device: "test", systemVersion: "26", plan: try plan(backBy: 40))
        log.estimate = .asleep(since: 10 * 60, confidence: .low)
        log.wokenAt = minute(55)
        let bar = BreakTimeline(log: log)
        #expect(bar.alarm == 1)
        #expect(bar.latestAlarm < 1)
    }
}
