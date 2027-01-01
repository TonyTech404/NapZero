import NapCore
import SwiftUI

/// Shown once. Explains the bar, then checks the alarms.
struct WelcomeView: View {
    let finish: () -> Void

    /// 12 minutes to fall asleep, a 20-minute nap, and the latest alarm at minute 35 of a 40-minute break.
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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    if let example = Self.example { BreakBar(timeline: example, height: 18) }
                    Text("Your minutes start when you sleep").font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                    Text("The alarm never passes the white line.").font(.footnote).foregroundStyle(Color.label)
                    NavigationLink("Set up alarms") { SetupView(finish: finish) }
                        .buttonStyle(.main)
                    Text("This is a test version. Set a normal alarm too.").font(.footnote).foregroundStyle(Color.label)
                }
                .padding(.horizontal, 10)
            }
        }
    }
}

struct SetupView: View {
    var finish: (() -> Void)?
    @State private var hasResent = false
    @State private var motion = false
    @State private var notifications = false
    @State private var phone: String?
    @State private var isChecking = true

    var body: some View {
        List {
            row("Motion", isOn: motion, fix: "Allow in Settings > Privacy & Security > Motion & Fitness.")
            row("Watch backup", isOn: notifications, fix: "Allow in Settings > Notifications.")
            row("iPhone backup", isOn: phone == nil, fix: phone ?? "")
            if let finish {
                Button("Done", action: finish).buttonStyle(.main).listRowBackground(Color.clear).listRowInsets(
                    EdgeInsets())
            }
            Button("Check again") { Task { await check() } }.disabled(isChecking)
            if finish == nil {
                Button(hasResent ? "Sending to iPhone" : "Send naps again") {
                    NapController.shared.sendAllLogsAgain()
                    hasResent = true
                }
                .disabled(hasResent)
            }
        }
        .navigationTitle("My alarms")
        .task { await check() }
    }

    @ViewBuilder
    private func row(_ title: String, isOn: Bool, fix: String) -> some View {
        if isChecking {
            InfoRow(icon: "hourglass", title: title, detail: "Checking…", tint: .label)
        } else if isOn {
            InfoRow(icon: "checkmark", title: title, detail: "Ready")
        } else {
            InfoRow(icon: "exclamationmark.triangle.fill", title: title, detail: fix, tint: .orange)
        }
    }

    private func check() async {
        isChecking = true
        notifications = await WatchNotifications.requestPermission()
        // Asking to record is what makes watchOS show the motion permission prompt.
        await WatchMotionHistory().startRecording(for: 60)
        // Sets a real alarm an hour ahead, then removes it.
        let id = UUID()
        phone = await PhoneLink.shared.setBackup(id: id, at: .now + 3600)
        if phone == nil { PhoneLink.shared.cancelBackup(id: id) }
        motion = WatchMotionHistory.isAvailable && WatchMotionHistory.authorization == .authorized
        isChecking = false
    }
}
