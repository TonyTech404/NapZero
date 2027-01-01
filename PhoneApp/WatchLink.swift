import Foundation
import NapCore
import WatchConnectivity

/// Handles alarm requests and nap logs from the watch.
final class WatchLink: NSObject, WCSessionDelegate, @unchecked Sendable {
    static let shared = WatchLink()
    static let logsChanged = Notification.Name("logsChanged")

    private struct Reply: @unchecked Sendable { let send: ([String: Any]) -> Void }

    func activate() {
        WCSession.default.delegate = self
        WCSession.default.activate()
    }

    func session(
        _ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void
    ) {
        let reply = Reply(send: replyHandler)
        switch BackupMessage(payload: message) {
        case .set(let id, let date):
            Task {
                do {
                    try await BackupAlarm.set(id: id, at: date)
                    reply.send(["ok": true])
                } catch {
                    reply.send(["error": error.localizedDescription])
                }
            }
        case .cancel(let id):
            BackupAlarm.cancel(id: id)
            reply.send(["ok": true])
        case nil:
            reply.send(["error": "The watch and iPhone apps don't match. Reinstall both."])
        }
    }

    /// Only cancellations are ever queued. An old request to set an alarm must never arrive late.
    func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        if case .cancel(let id) = BackupMessage(payload: userInfo) { BackupAlarm.cancel(id: id) }
    }

    func session(_ session: WCSession, didReceive file: WCSessionFile) {
        // The file is deleted when this method returns, so move it now.
        PhoneLogs.add(file.fileURL)
        NotificationCenter.default.post(name: Self.logsChanged, object: nil)
        // After a nap, today's reminder is no longer needed.
        Task { await AdviceStore.shared.refresh() }
    }

    enum Shared: String { case breaks, advice }

    /// Only the newest version matters, so each one replaces the last. Alarms never travel this way.
    /// Nil removes it. Everything else already shared stays.
    @MainActor
    func share(_ data: Data?, as key: Shared) {
        guard WCSession.default.activationState == .activated, WCSession.default.isWatchAppInstalled else { return }
        var context = WCSession.default.applicationContext
        context[key.rawValue] = data
        try? WCSession.default.updateApplicationContext(context)
        PrivateFiles.leaveMessagesOutOfBackups()
    }

    private func shareAll() {
        Task { @MainActor in
            BreakStore.shared.sendToWatch()
            await AdviceStore.shared.refresh()
        }
    }

    func sessionWatchStateDidChange(_ session: WCSession) { shareAll() }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        shareAll()
        NotificationCenter.default.post(name: Self.logsChanged, object: nil)
    }

    func sessionDidBecomeInactive(_ session: WCSession) {}
    func sessionDidDeactivate(_ session: WCSession) { session.activate() }
}

/// Logs are kept in Documents, so they also show up in the Files app.
enum PhoneLogs {
    static func add(_ file: URL) {
        let target = URL.documentsDirectory.appending(path: file.lastPathComponent)
        try? FileManager.default.removeItem(at: target)
        try? FileManager.default.copyItem(at: file, to: target)
        target.leaveOutOfBackups()
    }

    /// For logs saved by older versions.
    static func leaveOutOfBackups() {
        for log in all() { log.leaveOutOfBackups() }
        PrivateFiles.leaveMessagesOutOfBackups()
    }

    static func all() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: .documentsDirectory, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    /// Enough to know if the user napped today, without reading every file.
    static func latestNaps() -> [NapLog] {
        all().lazy.filter { $0.lastPathComponent.contains("_nap_") }.prefix(3)
            .compactMap { (try? Data(contentsOf: $0)).flatMap { try? NapLog.decoded(from: $0) } }
    }
}
