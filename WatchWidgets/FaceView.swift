import NapCore
import SwiftUI
import WidgetKit

/// "Alarm by 12:55" during a nap. Otherwise a button that opens the app.
struct FaceView: View {
    @Environment(\.widgetFamily) private var family
    let glance: NapGlance

    var body: some View {
        switch family {
        case .accessoryInline:
            Label(sentence, systemImage: icon)
        case .accessoryCorner:
            corner
        case .accessoryRectangular:
            rectangle
        default:
            circle
        }
    }

    private var circle: some View {
        ZStack {
            AccessoryWidgetBackground()
            if let time {
                VStack(spacing: -1) {
                    Image(systemName: icon).font(.system(size: 12, weight: .semibold)).widgetAccentable()
                    Text(time).font(.system(size: 15, weight: .semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 3)
            } else {
                Image(systemName: icon).font(.title2.weight(.semibold)).foregroundStyle(Color.eyelid).widgetAccentable()
            }
        }
        .accessibilityElement()
        .accessibilityLabel(sentence)
    }

    private var corner: some View {
        Image(systemName: icon)
            .font(.title2.weight(.semibold))
            .foregroundStyle(Color.eyelid)
            .widgetAccentable()
            .widgetLabel(sentence)
            .accessibilityLabel(sentence)
    }

    private var rectangle: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.title2.weight(.semibold)).foregroundStyle(Color.eyelid).widgetAccentable()
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.headline).widgetAccentable()
                Text(detail).font(time == nil ? .body : .title3.weight(.semibold)).monospacedDigit()
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .accessibilityElement()
        .accessibilityLabel(sentence)
    }

    // MARK: Words

    private var time: String? {
        switch glance {
        case .alarm(let date, _, _), .backup(let date): date.clock
        case .ready, .noAlarm: nil
        }
    }

    private var title: String {
        switch glance {
        case .ready: "NapZero"
        case .alarm(_, let isLatest, _): isLatest ? "Alarm by" : "Alarm at"
        case .backup: "Backup alarm"
        case .noAlarm: "No alarm set"
        }
    }

    private var detail: String {
        switch glance {
        case .ready: "Set up a nap"
        case .noAlarm: "Open NapZero"
        case .alarm, .backup: time ?? ""
        }
    }

    private var sentence: String {
        switch glance {
        case .ready: "Nap"
        case .alarm, .backup: "\(title) \(time ?? "")"
        case .noAlarm: "No alarm set"
        }
    }

    private var icon: String {
        switch glance {
        case .ready, .alarm: "alarm"
        case .backup, .noAlarm: "exclamationmark.triangle.fill"
        }
    }
}
