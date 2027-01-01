import SwiftUI

@main
struct SiestaApp: App {
    init() {
        // Must happen at launch: the watch can start this app in the background to set an alarm.
        WatchLink.shared.activate()
        ProStore.shared.onChange = {
            BreakStore.shared.sendToWatch()
            Task { await AdviceStore.shared.refresh() }
        }
        Task { await ProStore.shared.follow() }
        Task.detached(priority: .utility) { PhoneLogs.leaveOutOfBackups() }
        // Also at launch: iOS can start this app in the background when there is new sleep.
        Task { await AdviceStore.shared.start() }
    }

    var body: some Scene {
        WindowGroup { ContentView() }
            .backgroundTask(.appRefresh(AdviceStore.lookAgain)) { await AdviceStore.shared.refresh(.planned) }
    }
}
