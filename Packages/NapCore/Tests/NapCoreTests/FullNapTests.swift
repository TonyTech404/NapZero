import Foundation
import Testing

@testable import NapCore

@Suite struct FullNapTests {
    /// The whole idea: nothing is watched live until minute 18, then the recording fills in the past.
    @Test func sleepingBeforeTheSessionStartsStillWakesOnTime() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let plan = try AlarmPlan(NapRequest(start: start, sleepGoal: 20 * 60))
        let nap = SimulatedNap(onset: 12 * 60)
        var timeline = MotionTimeline()
        var woken: (time: Double, reason: WakeReason)?
        var readUpTo = 0.0
        for second in stride(from: 18.0 * 60, through: 48 * 60, by: 10) where woken == nil {
            let readable = second - 180  // Apple's documented lag
            // Like the app: re-read only from the last whole minute that was complete.
            timeline.setRecorded(nap.samples(from: readUpTo, to: readable), from: readUpTo, to: readable)
            readUpTo = (readable / 60).rounded(.down) * 60
            timeline.addLive(nap.samples(from: max(18 * 60, second - 10), to: second))
            let onset = SleepEstimator().estimate(timeline.blocks(until: second)).onset.map(start.addingTimeInterval)
            let now = start.addingTimeInterval(second)
            if let reason = plan.wakeReason(
                now: now, asleepSince: onset, sessionExpires: start.addingTimeInterval(48 * 60))
            {
                woken = (second, reason)
            }
        }
        let result = try #require(woken)
        #expect(result.reason == .sleepGoalReached)
        // Still at 12 minutes, 5 to settle, then 20 asleep.
        #expect(abs(result.time - 37 * 60) <= 60)
    }
}
