import NapCore
import WatchKit

@testable import SiestaWatch

/// Behaves like an alarm session, but the test decides what watchOS does with it.
final class FakeSession: WKExtendedRuntimeSession {
    private(set) var startsAt: Date?
    private(set) var vibrations = 0
    private var fakeState = WKExtendedRuntimeSessionState.notStarted

    /// Kept here, because Apple's own code reacts when it gets a delegate for a running session.
    private weak var listener: (any WKExtendedRuntimeSessionDelegate)?

    override var delegate: (any WKExtendedRuntimeSessionDelegate)? {
        get { listener }
        set { listener = newValue }
    }

    override var state: WKExtendedRuntimeSessionState { fakeState }
    override var expirationDate: Date? { nil }

    override func start(at date: Date) {
        startsAt = date
        fakeState = .scheduled
    }

    override func notifyUser(
        hapticType type: WKHapticType,
        repeatHandler: ((UnsafeMutablePointer<WKHapticType>) -> TimeInterval)? = nil
    ) { vibrations += 1 }

    /// watchOS answers right away here, which is the hardest case for the app.
    override func invalidate() { end(.none) }

    func run() {
        fakeState = .running
        listener?.extendedRuntimeSessionDidStart(self)
    }

    /// For a session that was already running when the app came back.
    func runQuietly() { fakeState = .running }

    func end(_ reason: WKExtendedRuntimeSessionInvalidationReason) {
        guard fakeState != .invalid else { return }
        fakeState = .invalid
        listener?.extendedRuntimeSession(self, didInvalidateWith: reason, error: nil)
    }
}

/// Keeps a list of what the app asked of watchOS and the iPhone.
@MainActor
final class FakeSystem {
    private(set) var sessions: [FakeSession] = []
    private(set) var watchBackups: [UUID: Date] = [:]
    private(set) var phoneBackups: [UUID: Date] = [:]
    private(set) var cancelledOnWatch: [UUID] = []
    private(set) var cancelledOnPhone: [UUID] = []
    private(set) var warnings = 0
    private(set) var sent: [URL] = []
    /// A new empty folder for each test, so a real nap is never touched.
    let logs = LogStore(root: .temporaryDirectory.appending(path: UUID().uuidString))
    /// Set to false to hold back the answer, like a slow iPhone.
    var answers = true
    var failure: String?

    var nothingCancelled: Bool { cancelledOnWatch.isEmpty && cancelledOnPhone.isEmpty }

    var system: NapSystem {
        NapSystem(
            newSession: { [self] in
                let session = FakeSession()
                sessions.append(session)
                return session
            },
            notify: { [self] id, date, title, _ in
                if title == "Siesta stopped early" {
                    warnings += 1
                    return nil
                }
                await answer()
                if failure == nil { watchBackups[id] = date }
                return failure
            },
            setPhoneBackup: { [self] id, date, _ in
                await answer()
                if failure == nil { phoneBackups[id] = date }
                return failure
            },
            cancelWatchBackup: { [self] in cancelledOnWatch.append($0) },
            cancelPhoneBackup: { [self] in cancelledOnPhone.append($0) },
            send: { [self] in sent.append($0) },
            showOnFace: { _ in },
            logs: logs
        )
    }

    private func answer() async {
        while !answers { try? await Task.sleep(for: .milliseconds(10)) }
    }
}
