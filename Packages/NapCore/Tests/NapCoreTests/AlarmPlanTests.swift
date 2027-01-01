import Foundation
import Testing

@testable import NapCore

private let start = Date(timeIntervalSince1970: 1_800_000_000)
private func minute(_ value: Double) -> Date { start.addingTimeInterval(value * 60) }

@Suite struct AlarmPlanTests {
    @Test func twentyMinuteNapMatchesTheDocument() throws {
        let plan = try AlarmPlan(NapRequest(start: start, sleepGoal: 20 * 60))
        #expect(plan.sessionStart == minute(18))
        #expect(plan.latestWake == minute(47))
        #expect(plan.wakeTime(asleepSince: minute(12)) == minute(32))
        #expect(plan.wakeTime(asleepSince: nil) == minute(47))
        #expect(plan.watchBackup == minute(48))
        #expect(plan.phoneBackup == minute(49))
    }

    @Test func backByLimitsTheWakeTime() throws {
        let plan = try AlarmPlan(NapRequest(start: start, sleepGoal: 20 * 60, backBy: minute(35)))
        #expect(plan.detectsSleep)
        #expect(plan.latestWake == minute(30))
        #expect(plan.wakeTime(asleepSince: minute(5)) == minute(25))
        #expect(plan.wakeTime(asleepSince: minute(15)) == minute(30))
    }

    @Test func breakShorterThanTheNapSkipsDetection() throws {
        let plan = try AlarmPlan(NapRequest(start: start, sleepGoal: 20 * 60, backBy: minute(20)))
        #expect(!plan.detectsSleep)
        #expect(plan.latestWake == minute(15))
        #expect(plan.sessionStart == minute(13))
        #expect(plan.wakeTime(asleepSince: minute(1)) == minute(15))
    }

    @Test func backByFarAwayIsCappedByTheSession() throws {
        let plan = try AlarmPlan(NapRequest(start: start, sleepGoal: 10 * 60, backBy: minute(300)))
        #expect(plan.latestWake == minute(37))
    }

    @Test func shortNapsStartTheSessionStraightAway() throws {
        let plan = try AlarmPlan(NapRequest(start: start, sleepGoal: 90))
        #expect(plan.sessionStart == start)
    }

    @Test func impossibleRequestsAreRefused() {
        #expect(throws: PlanError.sleepGoalTooShort) { try AlarmPlan(NapRequest(start: start, sleepGoal: 30)) }
        #expect(throws: PlanError.notEnoughTime) {
            try AlarmPlan(NapRequest(start: start, sleepGoal: 20 * 60, backBy: minute(5)))
        }
        #expect(throws: PlanError.notEnoughTime) {
            try AlarmPlan(NapRequest(start: start, sleepGoal: 20 * 60, backBy: minute(-30)))
        }
    }

    /// New York, 2027: the clock jumps from 2:00 to 3:00 on 14 March and repeats 1:00 to 2:00 on 7 November.
    @Test func backByFollowsTheClockWhenItChanges() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "America/New_York"))
        func date(_ month: Int, _ day: Int, _ hour: Int, _ minute: Int) throws -> Date {
            try #require(
                calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour, minute: minute)))
        }
        func minutesUntil(_ hour: Int, _ minute: Int, from now: Date) throws -> Double {
            let choice = try date(1, 1, hour, minute)
            return try #require(NapRequest.backBy(choice, after: now, calendar: calendar)).timeIntervalSince(now) / 60
        }
        #expect(try minutesUntil(13, 30, from: date(6, 1, 12, 45)) == 45)
        #expect(try minutesUntil(0, 15, from: date(6, 1, 23, 45)) == 30)
        // 3:30 is only 40 minutes after 1:50 that night, not 100.
        #expect(try minutesUntil(3, 30, from: date(3, 14, 1, 50)) == 40)
        // 2:30 doesn't exist that night. The next real time is 3:00, which is never later than asked.
        #expect(try minutesUntil(2, 30, from: date(3, 14, 1, 50)) == 10)
        // 1:30 comes twice. The first one is the safe one.
        #expect(try minutesUntil(1, 30, from: date(11, 7, 0, 50)) == 40)
    }

    @Test func wakesForEachReason() throws {
        let plan = try AlarmPlan(NapRequest(start: start, sleepGoal: 20 * 60))
        let expires = minute(48)
        #expect(plan.wakeReason(now: minute(31), asleepSince: minute(12), sessionExpires: expires) == nil)
        #expect(plan.wakeReason(now: minute(32), asleepSince: minute(12), sessionExpires: expires) == .sleepGoalReached)
        #expect(plan.wakeReason(now: minute(47), asleepSince: nil, sessionExpires: expires) == .latestWake)
        #expect(plan.wakeReason(now: minute(39), asleepSince: nil, sessionExpires: minute(40)) == .sessionEnding)
    }

    /// Checks the promise itself, across many combinations.
    @Test func neverWakesLateAndNeverOutlivesTheSession() throws {
        for goal in stride(from: 1.0, through: 120, by: 1) {
            for back in [nil] + stride(from: 6.0, through: 200, by: 7).map({ Optional($0) }) {
                let request = NapRequest(start: start, sleepGoal: goal * 60, backBy: back.map(minute))
                guard let plan = try? AlarmPlan(request) else {
                    Issue.record("refused \(goal) \(back ?? 0)")
                    continue
                }
                #expect(plan.sessionStart >= start)
                #expect(plan.latestWake > plan.sessionStart)
                #expect(plan.latestWake.timeIntervalSince(plan.sessionStart) <= AlarmPlan.usableSession)
                if let back { #expect(plan.phoneBackup < minute(back)) }
                for onset in [nil] + stride(from: 0.0, through: 60, by: 9).map({ Optional(minute($0)) }) {
                    let wake = plan.wakeTime(asleepSince: onset)
                    #expect(wake <= plan.latestWake)
                    #expect(wake > plan.sessionStart)
                }
            }
        }
    }
}
