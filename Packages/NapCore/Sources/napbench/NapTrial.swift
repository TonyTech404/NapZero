import Foundation
import NapCore

/// One pretend nap cut out of a lab night. It starts awake, like tapping Start, and ends at the alarm.
struct NapTrial: Sendable {
    let night: String
    /// True for lying down at the start of the night, false for waking up during it.
    let isBedtime: Bool
    let blocks: [MotionBlock]
    let isAsleep: [Bool?]
    /// The first block the lab called sleep.
    let onset: Int

    static let goal = 20 * 60.0
    /// The latest the app would ring for this goal. The same rule as `AlarmPlan`.
    static let latest = goal - AlarmPlan.sessionLead + AlarmPlan.usableSession

    struct Result: Sendable {
        /// Minutes between the lab's sleep onset and ours. Negative means we were too early.
        var onsetError: Double?
        /// Minutes the alarm rang before (negative) or after the moment it should have.
        var alarmError: Double
        /// Minutes the lab saw as sleep before the alarm.
        var realSleep: Double
    }

    /// Every time the person was awake for a while and then fell asleep.
    static func all(in night: LabNight, shortestWake: Int = 4) -> [NapTrial] {
        var trials: [NapTrial] = []
        var index = 0
        while index < night.isAsleep.count {
            guard night.isAsleep[index] == false, index == 0 || night.isAsleep[index - 1] != false else {
                index += 1
                continue
            }
            let length = Int(latest / MotionBlock.length)
            let range = index..<(index + length)
            guard range.upperBound <= night.blocks.count else { break }
            let asleep = Array(night.isAsleep[range])
            if let onset = asleep.firstIndex(of: true), onset >= shortestWake, !asleep[..<onset].contains(nil) {
                let blocks = night.blocks[range].map { block in
                    var block = block
                    block.index -= index
                    return block
                }
                trials.append(
                    NapTrial(
                        night: night.id, isBedtime: index == 0, blocks: blocks, isAsleep: asleep, onset: onset))
            }
            index += 1
        }
        return trials
    }

    /// Plays the nap back the way the app lives it: every check sees only the motion so far.
    func run(_ estimate: ([MotionBlock]) -> SleepEstimate) -> Result {
        let truth = Double(onset) * MotionBlock.length
        var alarm = Self.latest
        var found: TimeInterval?
        for count in Int((Self.goal - AlarmPlan.sessionLead) / MotionBlock.length)..<blocks.count {
            let now = Double(count) * MotionBlock.length
            found = estimate(Array(blocks[..<count])).onset
            if let found, found + Self.goal <= now {
                alarm = now
                break
            }
        }
        let ideal = min(truth + Self.goal, Self.latest)
        let slept = isAsleep.prefix(Int(alarm / MotionBlock.length)).count { $0 == true }
        return Result(
            onsetError: found.map { ($0 - truth) / 60 },
            alarmError: (alarm - ideal) / 60,
            realSleep: Double(slept) * MotionBlock.length / 60)
    }
}
