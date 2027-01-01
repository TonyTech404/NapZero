import NapCore
import WatchKit

/// Everything a nap asks of watchOS and the iPhone. The tests put stand-ins here,
/// so they can check every path of a nap without waiting for a real alarm.
@MainActor
struct NapSystem {
    var newSession: () -> WKExtendedRuntimeSession = { WKExtendedRuntimeSession() }
    /// These two return nil when it is set, or the reason it could not be.
    var notify: (_ id: UUID, _ date: Date, _ title: String, _ body: String) async -> String? = {
        await WatchNotifications.schedule(id: $0, at: $1, title: $2, body: $3)
    }
    var setPhoneBackup: (_ id: UUID, _ date: Date, _ tries: Int) async -> String? = {
        await PhoneLink.shared.setBackup(id: $0, at: $1, tries: $2)
    }
    var cancelWatchBackup: (UUID) -> Void = { WatchNotifications.cancel(id: $0) }
    var cancelPhoneBackup: (UUID) -> Void = { PhoneLink.shared.cancelBackup(id: $0) }

    var send: (URL) -> Void = { PhoneLink.shared.send($0) }
    var showOnFace: (NapGlance) -> Void = { FaceStore.show($0) }
    var logs = LogStore.shared

    /// Only for a nap the user has ended.
    func cancelBackups(_ id: UUID) {
        cancelWatchBackup(id)
        cancelPhoneBackup(id)
    }
}
