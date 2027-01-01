import SwiftUI

@main
struct NapZeroApp: App {
    init() {
        // Must happen at launch: the watch can start this app in the background to set an alarm.
        WatchLink.shared.activate()
        ProStore.shared.onChange = { BreakStore.shared.sendToWatch() }
        Task { await ProStore.shared.follow() }
    }

    var body: some Scene {
        WindowGroup { ContentView() }
    }
}
