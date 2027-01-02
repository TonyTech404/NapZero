import NapCore
import OSLog
import Observation
import WatchKit

/// Runs one nap from Start to the alarm.
///
/// The alarm check never waits for sensors: reading motion happens in a separate task.
@MainActor @Observable
final class NapController: NSObject {
    static let shared = NapController()

    enum Phase: Equatable {
        case ready
        /// Alarms are set. The session hasn't started yet.
        case waiting
        case watching
        case ringing
        case finished
        case problem(Problem)
    }

    enum Problem: Equatable {
        case notEnoughTime
        /// The watch's main alarm broke before it could ring.
        case mainAlarmFailed
        /// The alarm rang and nobody stopped it.
        case notStopped
    }

    enum Backup: Equatable { case checking, on, off }

    private(set) var phase = Phase.ready
    private(set) var log: NapLog?
    private(set) var watchBackup = Backup.checking
    private(set) var phoneBackup = Backup.checking
    /// Motion is still being read into the log after a nap.
    private(set) var isSaving = false

    @ObservationIgnored private var session: WKExtendedRuntimeSession?
    @ObservationIgnored private var pipeline: MotionPipeline?
    @ObservationIgnored private var alarmTask: Task<Void, Never>?
    @ObservationIgnored private var motionTask: Task<Void, Never>?
    @ObservationIgnored private var tapTask: Task<Void, Never>?
    @ObservationIgnored private var isRechecking = false
    private let system: NapSystem
    private let logger = Logger(subsystem: "com.napzero.prototype", category: "nap")

    init(system: NapSystem = NapSystem()) { self.system = system }

    // MARK: Starting

    /// Starts with the times on the first screen, whether from there, Siri or the Action button.
    func startNap() {
        let setup = NapSetup.shared
        begin(
            NapRequest(start: .now, sleepGoal: Double(setup.sleepMinutes) * 60, backBy: setup.backBy), kind: .nap)
        // A Back by time is for one nap only.
        if log != nil { setup.setBackBy(nil) }
    }

    /// Rings after about a minute and tries three faint taps on the way.
    func startAlarmTest() {
        let now = Date.now
        begin(NapRequest(start: now, sleepGoal: 120, backBy: now + 75, getUpTime: 0), kind: .alarmTest)
    }

    /// Pretends the nap began 25 minutes ago, still from minute 1 and asleep at minute 6.
    /// A 20-minute nap then ends in a minute.
    func startDemo() {
        begin(NapRequest(start: .now - 25 * 60, sleepGoal: 20 * 60), kind: .demo)
    }

    #if DEBUG
        /// `-start demo`, `test`, `later`, `awake` or `quick`, so a run can be scripted in the simulator.
        /// `later` starts its session after 30 seconds and rings after 2.5 minutes, like a tiny real nap.
        /// `awake` is a 30-minute nap without any sleep that reaches its latest time in 45 seconds.
        func startFromLaunchArgument() async {
            guard UserDefaults.standard.string(forKey: "start") != nil else { return }
            if UserDefaults.standard.string(forKey: "start") == "quick" {
                // Runs at once, like Siri does while the app is still opening.
                UserDefaults.standard.setVolatileDomain([:], forName: UserDefaults.argumentDomain)
                record("quick start", await QuickStart.run())
                return
            }
            while WKApplication.shared().applicationState != .active { try? await Task.sleep(for: .milliseconds(200)) }
            try? await Task.sleep(for: .seconds(1))
            switch UserDefaults.standard.string(forKey: "start") {
            case "demo": startDemo()
            case "test": startAlarmTest()
            case "later":
                begin(NapRequest(start: .now, sleepGoal: 180, backBy: .now + 150, getUpTime: 0), kind: .alarmTest)
            case "awake":
                begin(NapRequest(start: .now - 57 * 60 + 45, sleepGoal: 30 * 60), kind: .nap)
            default: return
            }
            UserDefaults.standard.setVolatileDomain([:], forName: UserDefaults.argumentDomain)
        }
    #endif

    func begin(_ request: NapRequest, kind: NapLog.Kind) {
        guard phase == .ready, session == nil else { return }
        let plan: AlarmPlan
        do {
            plan = try AlarmPlan(request)
        } catch {
            phase = .problem(.notEnoughTime)
            return
        }
        let device = WKInterfaceDevice.current()
        device.isBatteryMonitoringEnabled = true
        var log = NapLog(device: Self.model, systemVersion: device.systemVersion, plan: plan, kind: kind)
        log.batteryAtStart = device.batteryLevel >= 0 ? device.batteryLevel : nil
        self.log = log
        phase = .waiting
        watchBackup = .checking
        phoneBackup = .checking
        record("started", "goal \(Int(request.sleepGoal / 60)) min")

        let history: any MotionHistory = kind == .demo ? DemoMotionHistory() : WatchMotionHistory()
        pipeline = MotionPipeline(napStart: request.start, history: history)

        // The session can only be scheduled while the app is on screen, so it goes first.
        let session = system.newSession()
        session.delegate = self
        self.session = session
        session.start(at: max(plan.sessionStart, .now + 1))

        let id = log.id
        Task {
            await history.startRecording(for: plan.phoneBackup.timeIntervalSinceNow + 300)
            let failure = await system.notify(
                id, plan.watchBackup, "Time to get up", "This is Siesta's backup alarm.")
            guard self.log?.id == id, phase != .finished else {
                // The nap ended while watchOS was still answering.
                system.cancelWatchBackup(id)
                return
            }
            watchBackup = failure == nil ? .on : .off
            self.log?.watchBackupSet = failure == nil
            record(failure == nil ? "watch backup set" : "watch backup failed", failure)
        }
        setPhoneBackup(id: id, at: plan.phoneBackup)
    }

    /// Shows "off" after the first few tries, but keeps trying for a while longer.
    private func setPhoneBackup(id: UUID, at date: Date) {
        Task {
            for tries in [3, 10] {
                let failure = await system.setPhoneBackup(id, date, tries)
                guard log?.id == id, phase != .finished else {
                    // The nap ended while the iPhone was still answering.
                    system.cancelPhoneBackup(id)
                    return
                }
                phoneBackup = failure == nil ? .on : .off
                log?.phoneBackupSet = failure == nil
                record(failure == nil ? "phone backup set" : "phone backup failed", failure)
                if failure == nil { return }
            }
        }
    }

    // MARK: Relaunching

    /// Called at launch. Picks up a nap that was running when the app was closed.
    func restore() {
        guard log == nil else { return }
        guard let saved = system.logs.loadActive() else {
            updateFace()
            return
        }
        log = saved
        watchBackup = saved.watchBackupSet ? .on : .off
        phoneBackup = saved.phoneBackupSet ? .on : .off
        pipeline = MotionPipeline(
            napStart: saved.start, history: saved.kind == .demo ? DemoMotionHistory() : WatchMotionHistory()
        )
        switch saved.resume(at: .now) {
        case .saveResult:
            Task { await finish() }
        case .closeQuietly:
            record("app relaunched", "every alarm was long gone")
            Task { await finish(byUser: false) }
        case .askIfAwake:
            record("app relaunched", "alarm was not stopped")
            phase = .problem(.notStopped)
        case .mainAlarmFailed:
            record("app relaunched", "main alarm had failed")
            phase = .problem(.mainAlarmFailed)
        case .waitForSession:
            phase = .waiting
            record("app relaunched")
            if !saved.phoneBackupSet { setPhoneBackup(id: saved.id, at: saved.plan.phoneBackup) }
            expectSession(by: saved.plan.sessionStart + 30)
        }
    }

    /// After a relaunch we can't ask watchOS whether the session is still scheduled.
    /// If it hasn't been handed over by the time it was due, treat the main alarm as failed.
    private func expectSession(by date: Date) {
        Task {
            try? await Task.sleep(for: .seconds(max(5, date.timeIntervalSinceNow)))
            guard phase == .waiting, session == nil else { return }
            failMainAlarm("session was never handed over")
        }
    }

    private func failMainAlarm(_ detail: String) {
        log?.mainAlarmFailed = true
        record("main alarm failed", detail)
        phase = .problem(.mainAlarmFailed)
    }

    func adopt(_ session: WKExtendedRuntimeSession) {
        restore()
        session.delegate = self
        guard let log, !log.isEnded else {
            // The user already ended this nap.
            end(session)
            return
        }
        self.session = session
        if log.wokenAt != nil, session.state == .running {
            // The app was closed while ringing. Ring again.
            phase = .watching
            ring(log.wakeReason ?? .latestWake)
            record("session handed over", "ringing again")
        } else {
            phase = .waiting
            self.log?.mainAlarmFailed = false
            record("session handed over", "state \(session.state.rawValue)")
            if session.state == .running { beginWatching() }
        }
    }

    /// If a running session ends without any vibration, watchOS warns the user and offers to
    /// turn off the app's background sessions. So a nap that ends early gets one short vibration.
    private func end(_ session: WKExtendedRuntimeSession) {
        if session.state == .running, phase != .ringing { session.notifyUser(hapticType: .stop) }
        session.invalidate()
    }

    // MARK: Watching

    private func beginWatching() {
        guard phase == .waiting, let log, let pipeline else { return }
        phase = .watching
        record(
            "session started", String(format: "%.1f s after plan", Date.now.timeIntervalSince(log.plan.sessionStart)))

        alarmTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let wait = self?.checkAlarm() else { return }
                try? await Task.sleep(for: .seconds(wait))
            }
        }
        motionTask = Task { [weak self] in
            await pipeline.startLive()
            var nextRead = Date.distantPast
            while !Task.isCancelled {
                if Date.now >= nextRead {
                    nextRead = .now + 60
                    let check = await pipeline.readRecording(now: .now)
                    self?.log?.checks.append(check)
                }
                let estimate = await pipeline.estimate(now: .now)
                self?.update(estimate)
                try? await Task.sleep(for: .seconds(10))
            }
        }
        if log.kind == .alarmTest { tapTask = Task { await tryFaintTaps() } }
    }

    private func update(_ estimate: SleepEstimate) {
        guard let old = log?.estimate, old != estimate, phase == .watching else { return }
        log?.estimate = estimate
        // Log state changes only, not every small shift.
        if (old.onset == nil) != (estimate.onset == nil) || old.onset != estimate.onset {
            record("estimate changed", "\(estimate)")
        }
    }

    /// Rings if it is time. Otherwise returns how long to wait before checking again.
    private func checkAlarm() -> TimeInterval? {
        guard phase == .watching, let log else { return nil }
        let now = Date.now
        if let reason = log.plan.wakeReason(
            now: now, asleepSince: log.asleepSince, sessionExpires: session?.expirationDate)
        {
            ring(reason)
            return nil
        }
        let due = log.plan.wakeTime(asleepSince: log.asleepSince).timeIntervalSince(now)
        return min(5, max(0.1, due))
    }

    private func ring(_ reason: WakeReason) {
        guard phase == .watching, let session else { return }
        phase = .ringing
        // Ring first. Nothing below this line can stop the alarm from going off.
        let pattern = RisingHaptics()
        session.notifyUser(hapticType: pattern.first) { pattern.next($0) }

        if log?.wokenAt == nil { log?.wokenAt = .now }
        log?.wakeReason = reason
        record("alarm", "\(reason.rawValue), \(appState), session \(session.state.rawValue)")
    }

    /// Experiment E4: can the watch tap faintly while the app is in the background?
    private func tryFaintTaps() async {
        for number in 1...3 {
            try? await Task.sleep(for: .seconds(15))
            guard phase == .watching else { return }
            WKInterfaceDevice.current().play(.click)
            record("faint tap \(number)", appState)
        }
    }

    // MARK: Ending

    /// The user stopped the alarm, or woke up before it.
    func stop() {
        record(phase == .ringing ? "alarm stopped" : "ended early by user")
        // First, so the session's last callback can't be mistaken for a broken alarm.
        log?.isEnded = true
        if let session { end(session) }
        Task { await finish() }
    }

    /// Backups are only cancelled when the user ended the nap.
    private func finish(byUser: Bool = true) async {
        guard var log, phase != .finished else { return }
        log.isEnded = true
        self.log = log
        system.logs.saveActive(log)
        updateFace()
        isSaving = true
        phase = .finished
        for task in [alarmTask, motionTask, tapTask] { task?.cancel() }
        session = nil
        if byUser { system.cancelBackups(log.id) }

        // The app may only be opened hours later. The nap was over by the last alarm.
        let end = log.wokenAt ?? min(.now, log.plan.phoneBackup)
        if let pipeline {
            await pipeline.stopLive()
            let check = await pipeline.readRecording(now: end)
            let motion = await pipeline.packedMotion(until: end)
            log = self.log ?? log
            log.checks.append(check)
            log.motion = motion
        }
        log.wokenAt = end
        let battery = WKInterfaceDevice.current().batteryLevel
        log.batteryAtEnd = battery >= 0 ? battery : nil
        self.log = log
        pipeline = nil
        save()
        system.logs.clearActive()
        isSaving = false
    }

    func answer(_ answers: NapLog.Answers) { log?.answers = answers }

    func note(_ name: String, _ detail: String) { record(name, detail) }

    /// For starting again while the last result is still on screen.
    func leaveResult() async {
        while isSaving { try? await Task.sleep(for: .milliseconds(100)) }
        if phase == .finished { done() }
    }

    /// Leaves the summary and sends the log to the iPhone.
    func done() {
        save()
        log = nil
        phase = .ready
        sendLogs()
    }

    func dismissProblem() {
        guard log != nil else {
            phase = .ready
            return
        }
        record("user confirmed awake")
        Task { await finish() }
    }

    private func save() {
        guard let log else { return }
        do { try system.logs.save(log) } catch { logger.error("Could not save log: \(error)") }
    }

    /// For when the iPhone app was deleted, or a log went missing on the way.
    func sendAllLogsAgain() {
        system.logs.forgetSent()
        sendLogs()
    }

    private func sendLogs() { system.logs.unsent().forEach(system.send) }

    // MARK: Checking the recording again later

    func appBecameActive() {
        guard phase == .ready else { return }
        sendLogs()
        guard !isRechecking else { return }
        isRechecking = true
        Task {
            await recheckRecordings()
            isRechecking = false
        }
    }

    /// Tells data that arrives late from data that never arrives. Part of experiment E1.
    private func recheckRecordings() async {
        for file in system.logs.all().prefix(5) {
            guard let data = try? Data(contentsOf: file), var log = try? NapLog.decoded(from: data),
                log.kind == .nap, let end = log.wokenAt, !log.checks.contains(where: \.isLate),
                (600...(2 * 86_400)).contains(Date.now.timeIntervalSince(end))
            else { continue }
            let length = end.timeIntervalSince(log.start)
            let samples = await WatchMotionHistory().read(from: 0, to: length, napStart: log.start)
            var timeline = MotionTimeline()
            timeline.setRecorded(samples, from: 0, to: length)
            log.checks.append(
                .init(time: length, samplesPerMinute: timeline.recordedPerMinute(until: length), isLate: true))
            if let saved = try? system.logs.save(log) { system.send(saved) }
        }
    }

    // MARK: Logging

    private func record(_ name: String, _ detail: String? = nil) {
        logger.log("\(name, privacy: .public) \(detail ?? "", privacy: .public)")
        log?.events.append(.init(time: .now, name: name, detail: detail))
        if let log, phase != .finished { system.logs.saveActive(log) }
        updateFace()
    }

    /// Runs after the current step, so drawing the watch face never holds up an alarm.
    private func updateFace() {
        Task { system.showOnFace(NapGlance(log: log, now: .now)) }
    }

    private var appState: String {
        switch WKApplication.shared().applicationState {
        case .active: "app active"
        case .inactive: "app inactive"
        case .background: "app in background"
        @unknown default: "app state unknown"
        }
    }

    private static let model: String = {
        var size = 0
        sysctlbyname("hw.machine", nil, &size, nil, 0)
        var value = [UInt8](repeating: 0, count: size)
        sysctlbyname("hw.machine", &value, &size, nil, 0)
        return String(decoding: value.prefix { $0 != 0 }, as: UTF8.self)
    }()
}

// MARK: - Session callbacks

extension NapController: WKExtendedRuntimeSessionDelegate {
    nonisolated func extendedRuntimeSessionDidStart(_ session: WKExtendedRuntimeSession) {
        Task { @MainActor in self.beginWatching() }
    }

    nonisolated func extendedRuntimeSessionWillExpire(_ session: WKExtendedRuntimeSession) {
        Task { @MainActor in
            self.record("session will expire")
            self.ring(.sessionEnding)
        }
    }

    nonisolated func extendedRuntimeSession(
        _ session: WKExtendedRuntimeSession,
        didInvalidateWith reason: WKExtendedRuntimeSessionInvalidationReason,
        error: (any Error)?
    ) {
        let detail =
            "reason \(reason.rawValue)"
            + (error.map { ", code \(($0 as NSError).code), \($0.localizedDescription)" } ?? "")
        let stoppedByUser = reason == .none
        Task { @MainActor in await self.sessionEnded(detail, stoppedByUser: stoppedByUser) }
    }

    private func sessionEnded(_ detail: String, stoppedByUser: Bool) async {
        record("session ended", detail)
        guard log?.isEnded != true else { return }
        switch phase {
        case .ringing where stoppedByUser:
            await finish()
        case .ringing:
            // It rang until Apple's time limit and nobody stopped it. The backups must still go off.
            session = nil
            phase = .problem(.notStopped)
        case .waiting, .watching:
            // Something went wrong before the alarm. Both backups stay set.
            for task in [alarmTask, motionTask, tapTask] { task?.cancel() }
            session = nil
            failMainAlarm(detail)
            _ = await system.notify(
                UUID(), .now, "Siesta stopped early", "Open Siesta to check your backup alarm.")
        default:
            break
        }
    }
}

/// Starts gently, then gets stronger and faster.
private final class RisingHaptics: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    let first = WKHapticType.start

    func next(_ type: UnsafeMutablePointer<WKHapticType>) -> TimeInterval {
        lock.withLock {
            count += 1
            type.pointee = count < 4 ? .start : .notification
            return count < 4 ? 3 : 1.5
        }
    }
}
