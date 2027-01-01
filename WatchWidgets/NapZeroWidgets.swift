import AppIntents
import NapCore
import SwiftUI
import WidgetKit

@main
struct NapZeroWidgets: WidgetBundle {
    var body: some Widget {
        FaceWidget()
        StartNapControl()
    }
}

/// One button for Control Center, the Smart Stack and the Action button on Ultra.
struct StartNapControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "StartNap") {
            ControlWidgetButton(action: StartNapIntent()) {
                Label("Start nap", systemImage: "alarm")
            }
        }
        .displayName("Start nap")
        .description("Opens NapZero and starts your nap.")
    }
}

// MARK: - Watch face

struct FaceWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "Face", provider: FaceProvider()) { entry in
            FaceView(glance: entry.glance).containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("NapZero")
        .description("Opens NapZero. During a nap it shows your latest alarm.")
        .supportedFamilies([.accessoryCircular, .accessoryCorner, .accessoryRectangular, .accessoryInline])
    }
}

struct FaceEntry: TimelineEntry {
    let date: Date
    let glance: NapGlance
}

struct FaceProvider: TimelineProvider {
    func placeholder(in context: Context) -> FaceEntry { FaceEntry(date: .now, glance: .ready) }

    func getSnapshot(in context: Context, completion: @escaping (FaceEntry) -> Void) {
        completion(FaceEntry(date: .now, glance: FaceStore.load().shown(at: .now)))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FaceEntry>) -> Void) {
        let glance = FaceStore.load().shown(at: .now)
        var entries = [FaceEntry(date: .now, glance: glance)]
        // Falls back to "ready" by itself, so an old alarm time never stays on the face.
        if let expires = glance.expires { entries.append(FaceEntry(date: expires, glance: .ready)) }
        completion(Timeline(entries: entries, policy: .never))
    }
}
