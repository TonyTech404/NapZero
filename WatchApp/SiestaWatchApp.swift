import SwiftUI
import WatchKit

@main
struct SiestaWatchApp: App {
    @WKApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView(controller: .shared)
                .screenCheck()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { NapController.shared.appBecameActive() }
        }
    }
}

#if DEBUG
    /// `-bigText YES` and `-dimmed YES`, because the simulator can't switch these from a script.
    private struct ScreenCheck: ViewModifier {
        @Environment(\.dynamicTypeSize) private var textSize
        @Environment(\.isLuminanceReduced) private var isDimmed

        func body(content: Content) -> some View {
            content
                .environment(
                    \.dynamicTypeSize, UserDefaults.standard.bool(forKey: "bigText") ? .accessibility1 : textSize
                )
                .environment(\.isLuminanceReduced, UserDefaults.standard.bool(forKey: "dimmed") || isDimmed)
        }
    }
#endif

extension View {
    /// Debug builds only. Sheets need it too, because they don't inherit these settings.
    func screenCheck() -> some View {
        #if DEBUG
            modifier(ScreenCheck())
        #else
            self
        #endif
    }
}

final class AppDelegate: NSObject, WKApplicationDelegate {
    func applicationDidFinishLaunching() {
        PhoneLink.shared.activate()
        WatchNotifications.showWhileAppIsOpen()
        NapController.shared.restore()
        StartNapIntent.start = QuickStart.run
        Task.detached(priority: .utility) { LogStore.shared.leaveOutOfBackups() }
    }

    /// watchOS calls this when it relaunches the app for a scheduled alarm session.
    /// The session ends unless its delegate is set before this returns.
    func handle(_ extendedRuntimeSession: WKExtendedRuntimeSession) {
        NapController.shared.adopt(extendedRuntimeSession)
    }
}
