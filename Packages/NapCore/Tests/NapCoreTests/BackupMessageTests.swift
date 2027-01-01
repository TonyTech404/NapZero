import Foundation
import Testing

@testable import NapCore

@Suite struct BackupMessageTests {
    @Test func backupMessagesSurviveTheTrip() {
        let id = UUID()
        let date = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(BackupMessage(payload: BackupMessage.set(id: id, at: date).payload) == .set(id: id, at: date))
        #expect(BackupMessage(payload: BackupMessage.cancel(id: id).payload) == .cancel(id: id))
        #expect(BackupMessage(payload: ["action": "set", "id": id.uuidString]) == nil)
        #expect(BackupMessage(payload: [:]) == nil)
    }
}
