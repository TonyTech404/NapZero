import Foundation

/// One break laid out from 0 (start) to 1 (back at work), for drawing the break bar.
public struct BreakTimeline: Equatable, Sendable {
    /// Where sleep begins. Nil when no sleep was seen.
    public let fallsAsleep: Double?
    /// Where the alarm rings, or where the nap ended.
    public let alarm: Double
    /// The latest the alarm can ring. Never after 1.
    public let latestAlarm: Double

    /// A nap that hasn't happened yet, shown as late as it can be.
    public init(plan: AlarmPlan) {
        let asleep =
            plan.detectsSleep ? plan.latestWake.addingTimeInterval(-plan.request.sleepGoal) : plan.request.start
        self.init(plan: plan, asleepSince: asleep, alarm: plan.latestWake)
    }

    /// What really happened.
    public init(log: NapLog) {
        self.init(plan: log.plan, asleepSince: log.asleepSince, alarm: log.wokenAt ?? log.plan.latestWake)
    }

    private init(plan: AlarmPlan, asleepSince: Date?, alarm: Date) {
        let start = plan.request.start
        let end = max(plan.request.backBy ?? plan.latestWake, plan.latestWake, alarm)
        let length = max(1, end.timeIntervalSince(start))
        func place(_ date: Date) -> Double { min(1, max(0, date.timeIntervalSince(start) / length)) }
        fallsAsleep = asleepSince.flatMap { $0 < alarm ? place($0) : nil }
        self.alarm = place(alarm)
        latestAlarm = place(plan.latestWake)
    }
}
