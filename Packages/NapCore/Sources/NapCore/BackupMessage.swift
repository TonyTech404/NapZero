import Foundation

/// What the watch asks the iPhone to do with the backup alarm.
public enum BackupMessage: Sendable, Equatable {
    case set(id: UUID, at: Date)
    case cancel(id: UUID)

    public var payload: [String: Any] {
        switch self {
        case .set(let id, let date): ["action": "set", "id": id.uuidString, "at": date.timeIntervalSince1970]
        case .cancel(let id): ["action": "cancel", "id": id.uuidString]
        }
    }

    public init?(payload: [String: Any]) {
        guard let id = (payload["id"] as? String).flatMap(UUID.init(uuidString:)) else { return nil }
        switch payload["action"] as? String {
        case "set":
            guard let at = payload["at"] as? TimeInterval else { return nil }
            self = .set(id: id, at: Date(timeIntervalSince1970: at))
        case "cancel":
            self = .cancel(id: id)
        default:
            return nil
        }
    }
}
