import Foundation
import Testing

@testable import NapCore

@Suite struct NapGlanceTests {
    private let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    private func log(backBy minutes: Double? = nil, _ change: (inout NapLog) -> Void = { _ in }) throws -> NapLog {
        let request = NapRequest(start: start, sleepGoal: 1200, backBy: minutes.map { start + $0 * 60 })
        var log = NapLog(device: "", systemVersion: "", plan: try AlarmPlan(request))
        change(&log)
        return log
    }

    @Test func showsTheLatestAlarmDuringANap() throws {
        let nap = try log(backBy: 45)
        #expect(NapGlance(log: nap, now: start) == .alarm(at: start + 2400, isLatest: true, since: start))
        let short = try log(backBy: 20)
        #expect(NapGlance(log: short, now: start) == .alarm(at: start + 900, isLatest: false, since: start))
    }

    @Test func isReadyWithoutANap() throws {
        #expect(NapGlance(log: nil, now: start) == .ready)
        #expect(NapGlance(log: try log { $0.isEnded = true }, now: start) == .ready)
        #expect(NapGlance(log: try log(backBy: 45), now: start + 3600) == .ready)
    }

    @Test func neverPromisesAMainAlarmThatFailed() throws {
        let withBackup = try log(backBy: 45) {
            $0.mainAlarmFailed = true
            $0.watchBackupSet = true
        }
        #expect(NapGlance(log: withBackup, now: start) == .backup(at: start + 2460))
        let without = try log(backBy: 45) { $0.mainAlarmFailed = true }
        #expect(NapGlance(log: without, now: start) == .noAlarm(until: start + 2520))
    }

    @Test func showsTheBackupWhenTheAlarmWasNotStopped() throws {
        let nap = try log(backBy: 45) {
            $0.wokenAt = start + 1800
            $0.phoneBackupSet = true
        }
        #expect(NapGlance(log: nap, now: start + 1900) == .backup(at: start + 2520))
    }

    @Test func clearsItselfWhenTheAppCannot() {
        let glance = NapGlance.alarm(at: start, isLatest: true, since: start - 1200)
        #expect(glance.shown(at: start + 60) == glance)
        #expect(glance.shown(at: start + 120) == .ready)
        #expect(NapGlance.ready.expires == nil)
    }
}
