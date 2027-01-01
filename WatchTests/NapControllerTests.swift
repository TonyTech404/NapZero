import Foundation
import NapCore
import Testing

@testable import SiestaWatch

/// Runs the real nap code against stand-in alarms. The two rules that matter most:
/// every path ends in an alarm or with the user awake, and only the user can cancel a backup.
@MainActor @Suite(.serialized)
struct NapControllerTests {
    private let fake = FakeSystem()

    init() throws { try FileManager.default.createDirectory(at: fake.logs.root, withIntermediateDirectories: true) }

    private func wait(for condition: () -> Bool) async -> Bool {
        for _ in 0..<500 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
        return condition()
    }

    /// Long enough for anything that should not happen to show itself.
    private func settle() async { try? await Task.sleep(for: .milliseconds(200)) }

    /// A 20-minute nap that began this many minutes ago.
    private func request(minutesAgo: Double = 0, backIn minutes: Double? = nil) -> NapRequest {
        NapRequest(start: .now - minutesAgo * 60, sleepGoal: 20 * 60, backBy: minutes.map { .now + $0 * 60 })
    }

    /// A nap saved by an app that was then closed.
    private func savedNap(
        _ request: NapRequest, change: (inout NapLog) -> Void = { _ in }
    ) throws -> NapLog {
        var log = NapLog(device: "test", systemVersion: "26", plan: try AlarmPlan(request), kind: .demo)
        log.watchBackupSet = true
        log.phoneBackupSet = true
        change(&log)
        fake.logs.saveActive(log)
        // Read back, because saving rounds times to the millisecond.
        return try #require(fake.logs.loadActive())
    }

    // MARK: Starting

    @Test func startingSetsAllThreeAlarms() async throws {
        let nap = NapController(system: fake.system)
        fake.answers = false
        nap.begin(request(), kind: .demo)
        let log = try #require(nap.log)
        #expect(nap.phase == .waiting)
        #expect(fake.sessions.first?.startsAt == log.plan.sessionStart)
        await settle()
        // Never says a backup is on before the system confirmed it.
        #expect(nap.watchBackup == .checking && nap.phoneBackup == .checking)

        fake.answers = true
        #expect(await wait { nap.watchBackup == .on && nap.phoneBackup == .on })
        #expect(fake.watchBackups == [log.id: log.plan.watchBackup])
        #expect(fake.phoneBackups == [log.id: log.plan.phoneBackup])
    }

    @Test func saysWhenTheBackupsAreOff() async throws {
        fake.failure = "Not allowed"
        let nap = NapController(system: fake.system)
        nap.begin(request(), kind: .demo)
        #expect(await wait { nap.watchBackup == .off && nap.phoneBackup == .off })
        #expect(nap.phase == .waiting)
    }

    @Test func noTimeToNapSetsNothing() async throws {
        let nap = NapController(system: fake.system)
        nap.begin(request(backIn: 2), kind: .demo)
        #expect(nap.phase == .problem(.notEnoughTime))
        #expect(fake.sessions.isEmpty)
        nap.dismissProblem()
        #expect(nap.phase == .ready)
    }

    // MARK: Ending

    @Test func ringsAndStops() async throws {
        let nap = NapController(system: fake.system)
        // Back in 5 minutes, and 5 minutes are kept for getting up. So the latest alarm is now.
        nap.begin(request(minutesAgo: 10, backIn: 5), kind: .demo)
        let session = try #require(fake.sessions.first)
        #expect(await wait { nap.phoneBackup == .on })
        session.run()
        #expect(await wait { nap.phase == .ringing })
        #expect(session.vibrations == 1)
        #expect(fake.nothingCancelled)

        nap.stop()
        #expect(await wait { nap.phase == .finished && !nap.isSaving })
        let id = try #require(nap.log?.id)
        #expect(fake.cancelledOnWatch == [id] && fake.cancelledOnPhone == [id])
        #expect(nap.log?.wakeReason == .latestWake)
        #expect(fake.logs.all().count == 1 && fake.logs.loadActive() == nil)
    }

    @Test func wakingUpBeforeTheSession() async throws {
        let nap = NapController(system: fake.system)
        nap.begin(request(), kind: .demo)
        #expect(await wait { nap.phoneBackup == .on })
        nap.stop()
        #expect(await wait { nap.phase == .finished && !nap.isSaving })
        #expect(fake.cancelledOnWatch.count == 1 && fake.cancelledOnPhone.count == 1)
        #expect(fake.sessions.first?.state == .invalid)
        #expect(fake.warnings == 0)
    }

    /// Without one vibration, watchOS offers to switch off the app's alarms.
    @Test func wakingUpDuringTheSessionVibratesOnce() async throws {
        let nap = NapController(system: fake.system)
        nap.begin(request(), kind: .demo)
        let session = try #require(fake.sessions.first)
        session.run()
        #expect(await wait { nap.phase == .watching })
        nap.stop()
        #expect(await wait { nap.phase == .finished && !nap.isSaving })
        #expect(session.vibrations == 1)
        #expect(fake.warnings == 0)
        #expect(nap.log?.mainAlarmFailed == false)
    }

    /// The iPhone can answer after the user has already ended the nap.
    @Test func lateAnswersAreCancelledToo() async throws {
        fake.answers = false
        let nap = NapController(system: fake.system)
        nap.begin(request(), kind: .demo)
        let id = try #require(nap.log?.id)
        nap.stop()
        #expect(await wait { nap.phase == .finished && !nap.isSaving })
        nap.done()
        #expect(fake.sent.count == 1)
        fake.answers = true
        #expect(await wait { fake.cancelledOnWatch.count == 2 && fake.cancelledOnPhone.count == 2 })
        #expect(Set(fake.cancelledOnWatch + fake.cancelledOnPhone) == [id])
    }

    // MARK: When something goes wrong

    @Test func aBrokenSessionKeepsBothBackups() async throws {
        let nap = NapController(system: fake.system)
        nap.begin(request(), kind: .demo)
        let session = try #require(fake.sessions.first)
        session.run()
        #expect(await wait { nap.phase == .watching })
        session.end(.error)
        #expect(await wait { nap.phase == .problem(.mainAlarmFailed) && fake.warnings == 1 })
        #expect(fake.nothingCancelled)

        nap.dismissProblem()
        #expect(await wait { nap.phase == .finished && !nap.isSaving })
        #expect(fake.cancelledOnWatch.count == 1 && fake.cancelledOnPhone.count == 1)
    }

    @Test func anAlarmNobodyStopsKeepsBothBackups() async throws {
        let nap = NapController(system: fake.system)
        nap.begin(request(minutesAgo: 10, backIn: 5), kind: .demo)
        let session = try #require(fake.sessions.first)
        session.run()
        #expect(await wait { nap.phase == .ringing })
        session.end(.expired)
        #expect(await wait { nap.phase == .problem(.notStopped) })
        #expect(fake.nothingCancelled)
    }

    @Test func ringsBeforeWatchOSEndsTheSession() async throws {
        let nap = NapController(system: fake.system)
        nap.begin(request(), kind: .demo)
        let session = try #require(fake.sessions.first)
        session.run()
        #expect(await wait { nap.phase == .watching })
        nap.extendedRuntimeSessionWillExpire(session)
        #expect(await wait { nap.phase == .ringing })
        #expect(session.vibrations == 1)
    }

    // MARK: When the app was closed

    @Test func carriesOnAfterARelaunch() async throws {
        let log = try savedNap(request(minutesAgo: 10))
        let nap = NapController(system: fake.system)
        nap.restore()
        #expect(nap.phase == .waiting)
        #expect(nap.log?.id == log.id)
        await settle()
        #expect(fake.nothingCancelled)
    }

    @Test func aSessionHandedOverLateRingsAtOnce() async throws {
        // The latest alarm was due 5 minutes ago.
        _ = try savedNap(request(minutesAgo: 20, backIn: 0))
        let nap = NapController(system: fake.system)
        nap.restore()
        let session = FakeSession()
        session.runQuietly()
        nap.adopt(session)
        #expect(await wait { nap.phase == .ringing })
        #expect(session.vibrations == 1)
        #expect(fake.nothingCancelled)
    }

    /// The iPhone may be ringing at this very moment. Opening the watch app must not silence it.
    @Test func aRelaunchNeverCancelsARingingBackup() async throws {
        _ = try savedNap(request(minutesAgo: 20, backIn: 0))
        let nap = NapController(system: fake.system)
        nap.restore()
        await settle()
        #expect(nap.phase == .problem(.notStopped))
        #expect(fake.nothingCancelled)
    }

    @Test func ringsAgainIfItWasClosedWhileRinging() async throws {
        _ = try savedNap(request(minutesAgo: 20, backIn: 4)) { $0.wokenAt = .now - 30 }
        let nap = NapController(system: fake.system)
        nap.restore()
        #expect(nap.phase == .problem(.notStopped))
        let session = FakeSession()
        session.runQuietly()
        nap.adopt(session)
        #expect(nap.phase == .ringing)
        #expect(session.vibrations == 1)
        #expect(fake.nothingCancelled)
    }

    @Test func anOldNapIsSavedWithoutTouchingAlarms() async throws {
        let log = try savedNap(request(minutesAgo: 600, backIn: -560))
        let nap = NapController(system: fake.system)
        nap.restore()
        #expect(await wait { nap.phase == .finished && !nap.isSaving })
        #expect(fake.nothingCancelled)
        // Not the hours until someone opened the app.
        #expect(nap.log?.wokenAt == log.plan.phoneBackup)
    }

    @Test func aNapTheUserEndedStaysEnded() async throws {
        let log = try savedNap(request(minutesAgo: 10)) { $0.isEnded = true }
        let nap = NapController(system: fake.system)
        nap.restore()
        #expect(await wait { nap.phase == .finished && !nap.isSaving })
        #expect(fake.cancelledOnPhone == [log.id])

        // watchOS can still hand over the old session. One vibration, then it ends.
        let session = FakeSession()
        session.runQuietly()
        nap.adopt(session)
        #expect(session.state == .invalid && session.vibrations == 1)
        #expect(nap.phase == .finished)
    }
}
