import NapCore
import SwiftUI

/// One break, left to right: thin line awake, thick block asleep, upright line for the latest alarm.
struct BreakBar: View {
    let timeline: BreakTimeline
    var height: CGFloat = 18
    var colors = BreakBarColors.normal

    var body: some View {
        Canvas { context, size in
            let overhang = height / 6
            let line = max(3, height / 5)
            let post = max(2.5, height / 7)
            let middle = size.height / 2
            func x(_ part: Double) -> CGFloat { part * size.width }
            func bar(from: CGFloat, to: CGFloat, thickness: CGFloat, radius: CGFloat, _ color: Color) {
                guard to > from else { return }
                let box = CGRect(x: from, y: middle - thickness / 2, width: to - from, height: thickness)
                context.fill(Path(roundedRect: box, cornerRadius: radius), with: .color(color))
            }
            let alarm = x(timeline.alarm)
            let latest = min(x(timeline.latestAlarm), size.width - post)
            bar(from: alarm, to: size.width, thickness: line, radius: line / 2, colors.spare)
            let asleep = timeline.fallsAsleep.map(x)
            bar(from: 0, to: asleep.map { $0 + line } ?? alarm, thickness: line, radius: line / 2, colors.awake)
            if let asleep {
                // Leaves a small gap when the block ends at the latest alarm.
                bar(
                    from: asleep, to: min(alarm, latest - post / 2), thickness: height, radius: height / 3.4,
                    colors.asleep)
            }
            bar(from: latest, to: latest + post, thickness: height + overhang * 2, radius: post / 2, colors.latest)
        }
        .frame(height: height * 4 / 3)
        .accessibilityHidden(true)
    }
}
