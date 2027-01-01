import NapCore
import SwiftUI

extension Date {
    /// "12:55", or "00:55" on a 24-hour watch. Shown without AM or PM to stay short, like the watch's own clock.
    var clock: String { formatted(Date.FormatStyle().hour(.defaultDigits(amPM: .omitted)).minute()) }
}

func wholeMinutes(_ seconds: TimeInterval) -> Int { max(0, Int((seconds / 60).rounded())) }

/// A full-width capsule at least 44 pt tall.
struct WideButton: ButtonStyle {
    var fill = Color.eyelid
    var text = Color.ink
    var minHeight: CGFloat = 44
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.title3.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 8)
            .frame(maxWidth: .infinity, minHeight: minHeight)
            .background(fill, in: .capsule)
            .foregroundStyle(text)
            .opacity(isEnabled ? (configuration.isPressed ? 0.7 : 1) : 0.4)
            .contentShape(.capsule)
    }
}

extension ButtonStyle where Self == WideButton {
    static var main: WideButton { WideButton() }
    static var quiet: WideButton { WideButton(fill: .quietButton, text: .white) }
}

/// A row in a list on More and Setup.
struct InfoRow: View {
    let icon: String
    let title: String
    let detail: String
    var tint = Color.eyelid

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(tint).font(.title3).frame(width: 24).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(title)
                if !detail.isEmpty { Text(detail).font(.footnote).foregroundStyle(Color.label) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Simple faces for "How do you feel?".
struct FaceIcon: View {
    let feeling: NapLog.Answers.Feeling

    var body: some View {
        Canvas { context, size in
            let unit = size.width / 24
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * unit, y: y * unit) }
            var path = Path(ellipseIn: CGRect(x: 3 * unit, y: 3 * unit, width: 18 * unit, height: 18 * unit))
            func curve(_ from: CGPoint, _ to: CGPoint, _ control: CGPoint) {
                path.move(to: from)
                path.addQuadCurve(to: to, control: control)
            }
            if feeling == .groggy {
                curve(point(7, 9.8), point(10, 9.8), point(8.5, 11.4))
                curve(point(14, 9.8), point(17, 9.8), point(15.5, 11.4))
                path.addEllipse(in: CGRect(x: 10.4 * unit, y: 13.4 * unit, width: 3.2 * unit, height: 4 * unit))
            } else {
                for x in [8.5, 15.5] {
                    path.move(to: point(x, 9.4))
                    path.addLine(to: point(x, 10.2))
                }
                curve(
                    point(7.8, feeling == .fresh ? 13.6 : 15), point(16.2, feeling == .fresh ? 13.6 : 15),
                    point(12, feeling == .fresh ? 18.6 : 15))
            }
            context.stroke(
                path, with: .color(.eyelid),
                style: StrokeStyle(lineWidth: 1.8 * unit, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }
}
