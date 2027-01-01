import Foundation
import Testing

@testable import NapCore

@Suite struct NapLogTests {
    @Test func survivesSavingAndLoading() throws {
        let plan = try AlarmPlan(NapRequest(start: Date(timeIntervalSince1970: 1_800_000_000), sleepGoal: 1200))
        var log = NapLog(device: "Watch7,14", systemVersion: "26.2", plan: plan)
        let samples = SimulatedNap(onset: 60).samples(from: 0, to: 120)
        log.motion = PackedMotion(samples)
        log.estimate = .asleep(since: 60, confidence: .low)
        log.kind = .demo
        log.checks = [.init(time: 120, samplesPerMinute: [3000, 2900])]
        log.events = [.init(time: log.start, name: "started", detail: "goal 20 min")]
        log.wokenAt = log.start.addingTimeInterval(120)
        log.wakeReason = .sleepGoalReached
        log.watchBackupSet = true
        log.phoneBackupSet = true
        log.mainAlarmFailed = true
        log.isEnded = true
        log.batteryAtStart = 0.5
        log.batteryAtEnd = 0.25
        log.answers = .init(slept: .yes, feeling: .fresh)
        let loaded = try NapLog.decoded(from: log.encoded())
        #expect(loaded == log)
        #expect(loaded.motion.samples.count == 6000)
        #expect(
            zip(loaded.motion.samples, samples).allSatisfy {
                abs($0.time - $1.time) < 0.001 && abs($0.x - $1.x) < 0.0002 && abs($0.z - $1.z) < 0.0002
            })
    }

    @Test func logsFromOlderVersionsStillOpen() throws {
        let plan = try AlarmPlan(NapRequest(start: Date(timeIntervalSince1970: 1_800_000_000), sleepGoal: 1200))
        let log = NapLog(device: "test", systemVersion: "26", plan: plan)
        var json = try #require(JSONSerialization.jsonObject(with: log.encoded()) as? [String: Any])
        for key in json.keys where !["id", "device", "systemVersion", "plan", "kind"].contains(key) { json[key] = nil }
        let old = try JSONSerialization.data(withJSONObject: json)
        #expect(try NapLog.decoded(from: old) == log)
    }

    @Test func onlyPromisesBackupsThatAreSetAndStillToCome() throws {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let plan = try AlarmPlan(NapRequest(start: start, sleepGoal: 20 * 60))
        var log = NapLog(device: "test", systemVersion: "26", plan: plan)
        #expect(log.nextBackup(after: start) == nil)
        log.phoneBackupSet = true
        #expect(log.nextBackup(after: start) == plan.phoneBackup)
        log.watchBackupSet = true
        #expect(log.nextBackup(after: start) == plan.watchBackup)
        #expect(log.nextBackup(after: plan.watchBackup) == plan.phoneBackup)
        #expect(log.nextBackup(after: plan.phoneBackup) == nil)
    }

    @Test func anOpenNapIsNeverClosedWhileAnAlarmCouldStillMatter() throws {
        let plan = try AlarmPlan(NapRequest(start: Date(timeIntervalSince1970: 1_800_000_000), sleepGoal: 20 * 60))
        let open = NapLog(device: "test", systemVersion: "26", plan: plan)
        #expect(open.resume(at: plan.sessionStart) == .waitForSession)
        #expect(open.resume(at: plan.watchBackup) == .waitForSession)
        // The iPhone alarm may be ringing right now.
        #expect(open.resume(at: plan.phoneBackup + 1) == .askIfAwake)
        #expect(open.resume(at: plan.phoneBackup + 30 * 60) == .askIfAwake)
        #expect(open.resume(at: plan.phoneBackup + 31 * 60) == .closeQuietly)

        var failed = open
        failed.mainAlarmFailed = true
        #expect(failed.resume(at: plan.sessionStart) == .mainAlarmFailed)
        #expect(failed.resume(at: plan.phoneBackup + 1) == .askIfAwake)

        var rang = open
        rang.wokenAt = plan.latestWake
        #expect(rang.resume(at: plan.latestWake + 5) == .askIfAwake)
        rang.isEnded = true
        #expect(rang.resume(at: plan.latestWake + 5) == .saveResult)
    }

    @Test func recordingShareIgnoresTheNewestMinutes() {
        let check = NapLog.RecordingCheck(
            time: 18 * 60, samplesPerMinute: Array(repeating: 3000, count: 15) + [0, 0, 0])
        #expect(check.share() == 1)
        #expect(NapLog.RecordingCheck(time: 18 * 60, samplesPerMinute: []).share() == 0)
        #expect(NapLog.RecordingCheck(time: 60, samplesPerMinute: [3000]).share() == nil)
        #expect(NapLog.RecordingCheck(time: 120, samplesPerMinute: [3000, 1500], isLate: true).share() == 0.75)
    }
}
