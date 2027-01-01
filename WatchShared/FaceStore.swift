import Foundation
import NapCore
import WidgetKit

/// Hands the current nap from the app to the watch face. Only the alarm time is shared, no motion or sleep data.
enum FaceStore {
    private static let key = "glance"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: "group.com.napzero.prototype") }

    static func load() -> NapGlance {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(NapGlance.self, from: $0) } ?? .ready
    }

    static func show(_ glance: NapGlance) {
        guard glance != load() else { return }
        defaults?.set(try? JSONEncoder().encode(glance), forKey: key)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// The last time Siri or a button asked for a nap, and what it was told. It stays on the watch, for testing.
    static func noteQuickStart(_ answer: String) {
        let process = Bundle.main.bundleIdentifier ?? "unknown"
        defaults?.set("\(Date.now.ISO8601Format()) \(process): \(answer)", forKey: "lastQuickStart")
    }
}
