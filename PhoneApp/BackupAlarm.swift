import ActivityKit
import AlarmKit
import Foundation
import SwiftUI

/// The iPhone's system alarm. It rings through silent mode and Focus.
enum BackupAlarm {
    enum Failure: LocalizedError {
        case notAllowed
        case alreadyCancelled
        var errorDescription: String? {
            switch self {
            case .notAllowed: "Open Siesta on your iPhone and allow alarms."
            case .alreadyCancelled: "This nap already ended."
            }
        }
    }

    private struct Metadata: AlarmMetadata {}
    private static let cancelledKey = "cancelledAlarms"

    static var permission: AlarmManager.AuthorizationState { AlarmManager.shared.authorizationState }
    static var isAllowed: Bool { permission == .authorized }

    static func requestPermission() async -> AlarmManager.AuthorizationState {
        (try? await AlarmManager.shared.requestAuthorization()) ?? permission
    }

    static func set(id: UUID, at date: Date) async throws {
        guard isAllowed else { throw Failure.notAllowed }
        guard !cancelled.contains(id.uuidString) else { throw Failure.alreadyCancelled }
        // The watch asks again if it didn't hear back, so it may already be set.
        if (try? AlarmManager.shared.alarms)?.contains(where: { $0.id == id }) == true { return }
        let alert: AlarmPresentation.Alert
        if #available(iOS 26.1, *) {
            alert = AlarmPresentation.Alert(title: "Time to get up")
        } else {
            alert = AlarmPresentation.Alert(
                title: "Time to get up",
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill")
            )
        }
        let attributes = AlarmAttributes<Metadata>(presentation: AlarmPresentation(alert: alert), tintColor: .eyelid)
        _ = try await AlarmManager.shared.schedule(
            id: id, configuration: .alarm(schedule: .fixed(date), attributes: attributes))
    }

    static func cancel(id: UUID) {
        // Remember it, in case this arrives before the request to set the alarm.
        // The watch can send it more than once, so keep each one only once.
        let others = cancelled.filter { $0 != id.uuidString }
        UserDefaults.standard.set(Array((others + [id.uuidString]).suffix(20)), forKey: cancelledKey)
        try? AlarmManager.shared.stop(id: id)
        try? AlarmManager.shared.cancel(id: id)
    }

    /// Times of the alarms iOS says are set right now.
    static var scheduled: [Date] {
        ((try? AlarmManager.shared.alarms) ?? []).compactMap {
            if case .fixed(let date) = $0.schedule { date } else { nil }
        }.sorted()
    }

    static func cancelAll() {
        for alarm in (try? AlarmManager.shared.alarms) ?? [] { cancel(id: alarm.id) }
    }

    private static var cancelled: [String] { UserDefaults.standard.stringArray(forKey: cancelledKey) ?? [] }
}
