import Foundation
import NapCore
import UserNotifications
import WatchConnectivity

/// Second alarm: a watch notification that needs no running app.
enum WatchNotifications {
    private static var center: UNUserNotificationCenter { .current() }

    static func requestPermission() async -> Bool {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        // The answer above can be false right after the user taps Allow, so read the real setting.
        return await center.notificationSettings().authorizationStatus == .authorized
    }

    /// Returns nil when the notification is set, or the reason it could not be.
    /// watchOS accepts requests it will never show, so permission is checked first.
    static func schedule(id: UUID, at date: Date, title: String, body: String) async -> String? {
        guard await requestPermission() else { return "Notifications are not allowed" }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: id.uuidString, content: content, trigger: trigger))
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    /// watchOS hides an app's own notifications while the app is on screen. A backup alarm must always show.
    static func showWhileAppIsOpen() { center.delegate = presenter }

    private static let presenter = Presenter()

    private final class Presenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
        func userNotificationCenter(
            _ center: UNUserNotificationCenter, willPresent notification: UNNotification
        ) async -> UNNotificationPresentationOptions {
            [.banner, .list, .sound]
        }
    }

    static func cancel(id: UUID) {
        center.removePendingNotificationRequests(withIdentifiers: [id.uuidString])
        center.removeDeliveredNotifications(withIdentifiers: [id.uuidString])
    }
}

/// Third alarm: asks the iPhone to set a system alarm. Also sends finished logs over.
final class PhoneLink: NSObject, WCSessionDelegate, @unchecked Sendable {
    static let shared = PhoneLink()
    private var session: WCSession { .default }

    func activate() {
        session.delegate = self
        session.activate()
    }

    /// Returns nil when the iPhone confirmed the alarm, or the reason it could not.
    /// The link often isn't up yet just after launch, so it tries every 3 seconds.
    func setBackup(id: UUID, at date: Date, tries: Int = 4) async -> String? {
        var failure: String?
        for attempt in 1...tries {
            failure = await requestBackup(id: id, at: date)
            if failure == nil { break }
            if attempt < tries { try? await Task.sleep(for: .seconds(3)) }
        }
        return failure
    }

    private func requestBackup(id: UUID, at date: Date) async -> String? {
        await withCheckedContinuation { continuation in
            session.sendMessage(BackupMessage.set(id: id, at: date).payload) { reply in
                continuation.resume(returning: reply["error"] as? String)
            } errorHandler: { _ in
                // Apple's own text here is written for developers.
                continuation.resume(returning: "Can't reach your iPhone. Keep it close, then check again.")
            }
        }
    }

    func cancelBackup(id: UUID) {
        let message = BackupMessage.cancel(id: id).payload
        session.sendMessage(
            message,
            replyHandler: { _ in },
            errorHandler: { [weak self] _ in
                // Out of reach: queue it. If it arrives late the iPhone rings, which is the safe way round.
                self?.session.transferUserInfo(BackupMessage.cancel(id: id).payload)
            }
        )
    }

    func send(_ file: URL) {
        guard !session.outstandingFileTransfers.contains(where: { $0.file.fileURL == file }) else { return }
        session.transferFile(file, metadata: nil)
    }

    func session(_ session: WCSession, activationDidCompleteWith state: WCSessionActivationState, error: Error?) {
        receive(session.receivedApplicationContext)
    }

    /// Saved breaks and nap advice from the iPhone.
    func session(_ session: WCSession, didReceiveApplicationContext context: [String: Any]) { receive(context) }

    private func receive(_ context: [String: Any]) {
        let breaks = context["breaks"] as? Data
        let advice = context["advice"] as? Data
        Task { @MainActor in
            if let breaks { NapSetup.shared.receive(breaks: breaks) }
            NapSetup.shared.receive(advice: advice)
        }
        PrivateFiles.leaveMessagesOutOfBackups()
    }

    func session(_ session: WCSession, didFinish transfer: WCSessionFileTransfer, error: Error?) {
        if error == nil { LogStore.shared.markSent(transfer.file.fileURL) }
    }
}
