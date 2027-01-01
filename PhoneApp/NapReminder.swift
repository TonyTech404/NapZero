import Foundation
import UserNotifications

/// One notification before the break. It never says how long the user slept, because others can see a lock screen.
enum NapReminder {
    private static let id = "napAdvice"
    private static var center: UNUserNotificationCenter { .current() }

    static func isAllowed() async -> Bool {
        [.authorized, .provisional].contains(await center.notificationSettings().authorizationStatus)
    }

    static func requestPermission() async -> Bool {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        return await isAllowed()
    }

    static func set(at date: Date, napMinutes: Int) async {
        let content = UNMutableNotificationContent()
        content.title = "Time for a nap?"
        content.body = "Your break is coming up. A \(napMinutes) min nap fits."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        // Same name each time, so a new reminder replaces the last one.
        try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }

    static func cancel() { center.removePendingNotificationRequests(withIdentifiers: [id]) }
}
