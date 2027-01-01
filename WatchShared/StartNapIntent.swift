import AppIntents

/// Starts a nap from Siri, Control Center or the Action button.
///
/// It always opens the app, because watchOS only accepts an alarm session from an app that is on screen.
struct StartNapIntent: AppIntent {
    static let title: LocalizedStringResource = "Start nap"
    static let description = IntentDescription("Opens NapZero and starts a nap with the times on its first screen.")
    static let supportedModes: IntentModes = .foreground(.immediate)

    /// Set by the app at launch. The watch face extension knows this intent but never runs it.
    @MainActor static var start: (() async -> String)?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let answer = await Self.start?() ?? "Open NapZero to start your nap."
        return .result(dialog: "\(answer)")
    }
}
