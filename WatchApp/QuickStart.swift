import AppIntents
import NapCore
import WatchKit

/// Starts a nap from Siri, Control Center or the Action button, and says what happened.
@MainActor
enum QuickStart {
    static func run() async -> String {
        let controller = NapController.shared
        // The app is opening. watchOS refuses an alarm session until it is on screen.
        for _ in 0..<50 where WKApplication.shared().applicationState != .active {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard WKApplication.shared().applicationState == .active else {
            return "No nap started. Open NapZero and tap Start nap."
        }
        guard UserDefaults.standard.bool(forKey: "hasSeenSetup") else { return "First, set up your alarms in NapZero." }

        switch controller.phase {
        case .waiting, .watching, .ringing: return running(controller.log) ?? "Your nap has already started."
        case .problem where controller.log != nil: return "Your last nap needs a look. Open NapZero."
        case .finished: await controller.leaveResult()
        case .problem: controller.dismissProblem()
        case .ready: break
        }
        controller.startNap()
        return running(controller.log) ?? "No nap started. Your Back by time is too soon."
    }

    private static func running(_ log: NapLog?) -> String? {
        guard let plan = log?.plan else { return nil }
        return "Alarm \(plan.detectsSleep ? "by" : "at") \(plan.latestWake.clock)."
    }
}

struct NapZeroShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartNapIntent(),
            phrases: [
                "Start a nap with \(.applicationName)",
                "Start a nap in \(.applicationName)",
                "Nap with \(.applicationName)",
                "Start \(.applicationName)",
            ],
            shortTitle: "Start nap",
            systemImageName: "alarm"
        )
    }
}
