import NapCore
import SwiftUI

/// Shown once. Explains the break bar and the three alarms, then asks to allow the iPhone alarm.
struct WelcomeView: View {
    let setUp: () async -> Void
    @State private var isWorking = false

    /// A 40-minute break: asleep after about 12 minutes, woken at 32, latest alarm at 35.
    private static let example: BreakTimeline? = {
        let start = Date(timeIntervalSinceReferenceDate: 0)
        guard let plan = try? AlarmPlan(NapRequest(start: start, sleepGoal: 1200, backBy: start + 2400)) else {
            return nil
        }
        var log = NapLog(device: "", systemVersion: "", plan: plan)
        log.estimate = .asleep(since: 720, confidence: .medium)
        log.wokenAt = start + 1920
        return BreakTimeline(log: log)
    }()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Nap on your break. Never late back.").font(.largeTitle.bold())
                        .accessibilityAddTraits(.isHeader)
                    Text("The minutes start when you fall asleep. The alarm never goes past your latest time.")
                        .foregroundStyle(.secondary)
                }
                if let example = Self.example {
                    VStack(alignment: .leading, spacing: 12) {
                        BreakBar(timeline: example, height: 44)
                        key("Thin line", "you're awake")
                        key("Thick block", "you're asleep")
                        key("Upright line", "the latest the alarm can ring")
                    }
                }
                VStack(alignment: .leading, spacing: 18) {
                    alarm(
                        "applewatch.radiowaves.left.and.right", "Main alarm on your watch",
                        "Taps your wrist to wake you")
                    alarm("applewatch", "Backup on your watch", "Rings 1 minute after your latest time")
                    alarm(
                        "iphone.radiowaves.left.and.right", "Backup on your iPhone",
                        "Rings 1 minute later, even on silent")
                }
                Text("This is a test version. Set a normal alarm too.").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(EdgeInsets(top: 48, leading: 24, bottom: 24, trailing: 24))
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom) {
            Button {
                isWorking = true
                Task { await setUp() }
            } label: {
                Text("Set up alarms").font(.headline).frame(maxWidth: .infinity, minHeight: 54)
                    .background(Color.accent, in: .capsule).foregroundStyle(Color.onAccent)
            }
            .buttonStyle(.plain)
            .disabled(isWorking)
            .padding(EdgeInsets(top: 8, leading: 24, bottom: 8, trailing: 24))
            .background(.background)
        }
    }

    private func key(_ name: String, _ meaning: String) -> some View {
        Text("\(Text(name).fontWeight(.semibold)): \(meaning)").font(.subheadline)
    }

    private func alarm(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title2).foregroundStyle(Color.accent).frame(width: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}
