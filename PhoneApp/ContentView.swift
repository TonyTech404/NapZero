import AlarmKit
import NapCore
import SwiftUI
import WatchConnectivity

/// What the iPhone knows about the alarms and naps. Shared by the screens below.
@MainActor @Observable
final class PhoneModel {
    struct Entry: Identifiable {
        let url: URL
        /// Missing if the file can't be read. It is still listed, so nothing disappears quietly.
        let log: NapLog?
        var id: URL { url }
    }

    private(set) var alarmsAllowed = BackupAlarm.isAllowed
    private(set) var watchAppInstalled = false
    private(set) var entries: [Entry] = []
    private(set) var scheduled: [Date] = []
    private(set) var testMessage: String?

    func refresh() async {
        alarmsAllowed = BackupAlarm.isAllowed
        scheduled = BackupAlarm.scheduled
        watchAppInstalled = WCSession.default.activationState == .activated && WCSession.default.isWatchAppInstalled
        entries = await Task.detached {
            PhoneLogs.all().map { url in
                Entry(url: url, log: (try? Data(contentsOf: url)).flatMap { try? NapLog.decoded(from: $0) })
            }
        }.value
    }

    func allowAlarms() async { alarmsAllowed = await BackupAlarm.requestPermission() }

    /// Alarms are set and cancelled by the watch, so this follows changes while the app is open.
    func followAlarms() async {
        for await _ in AlarmManager.shared.alarmUpdates { scheduled = BackupAlarm.scheduled }
    }

    func tryAlarm() async {
        let date = Date.now + 60
        do {
            try await BackupAlarm.set(id: UUID(), at: date)
            testMessage = "Rings at \(date.formatted(date: .omitted, time: .standard)). Lock your iPhone now."
        } catch {
            testMessage = error.localizedDescription
        }
        scheduled = BackupAlarm.scheduled
    }

    func cancelAll() {
        BackupAlarm.cancelAll()
        testMessage = nil
        scheduled = BackupAlarm.scheduled
    }
}

struct ContentView: View {
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("hasSeenWelcome") private var hasSeenWelcome = false
    @State private var model = PhoneModel()

    var body: some View {
        NavigationStack {
            List {
                AlarmSection(model: model)
                Section("Your naps") {
                    if model.entries.isEmpty {
                        Text("Your naps show here after you finish one on your watch.").foregroundStyle(.secondary)
                    }
                    ForEach(model.entries) { entry in
                        if let log = entry.log {
                            NavigationLink {
                                NapDetail(log: log, url: entry.url)
                            } label: {
                                NapRow(log: log)
                            }
                        } else {
                            ShareLink(item: entry.url) {
                                LabeledContent("This nap can't be read", value: entry.url.lastPathComponent)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Naps")
            .toolbar {
                NavigationLink {
                    ToolsView(model: model)
                } label: {
                    Label("Test tools", systemImage: "slider.horizontal.3")
                }
            }
            .refreshable { await model.refresh() }
        }
        .tint(.accent)
        .fullScreenCover(isPresented: Binding(get: { !hasSeenWelcome }, set: { if !$0 { hasSeenWelcome = true } })) {
            WelcomeView {
                await model.allowAlarms()
                hasSeenWelcome = true
            }
        }
        .task { await model.refresh() }
        .task { await model.followAlarms() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await model.refresh() } } }
        .onReceive(NotificationCenter.default.publisher(for: WatchLink.logsChanged).receive(on: RunLoop.main)) { _ in
            Task { await model.refresh() }
        }
    }
}

private struct AlarmSection: View {
    let model: PhoneModel

    var body: some View {
        Section {
            row(
                "Watch app", "applewatch", model.watchAppInstalled ? "Installed" : "Not installed",
                isOn: model.watchAppInstalled)
            row("iPhone backup", "iphone", backup, isOn: model.alarmsAllowed)
            if model.alarmsAllowed {
                Button("Try the iPhone alarm") { Task { await model.tryAlarm() } }
                    .buttonStyle(SoftButton())
                    .listRowSeparator(.hidden, edges: .top)
            } else {
                Button("Allow alarms") { Task { await model.allowAlarms() } }
                    .buttonStyle(SoftButton())
                    .listRowSeparator(.hidden, edges: .top)
            }
        } footer: {
            if let message = model.testMessage { Text(message) }
        }
    }

    private var backup: String {
        if !model.alarmsAllowed { return "Not allowed" }
        return model.scheduled.first.map { "Set for \($0.formatted(date: .omitted, time: .shortened))" } ?? "Ready"
    }

    private func row(_ title: String, _ icon: String, _ value: String, isOn: Bool) -> some View {
        LabeledContent {
            HStack(spacing: 4) {
                if !isOn {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange).accessibilityHidden(
                        true)
                }
                Text(value)
            }
        } label: {
            Label {
                Text(title)
            } icon: {
                Image(systemName: icon).foregroundStyle(Color.accent)
            }
        }
    }
}

private struct SoftButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(Color.accent.opacity(configuration.isPressed ? 0.25 : 0.14), in: .capsule)
            .foregroundStyle(Color.accent)
    }
}

// MARK: - Naps

/// What to say about a finished nap. Never claims more than an estimate.
private func title(of log: NapLog) -> String {
    if log.kind == .alarmTest { return "Alarm test" }
    if let asleep = log.timeAsleep { return "About \(Int((asleep / 60).rounded())) min" }
    return log.estimate == .unknown ? "Not sure you slept" : "No clear sleep"
}

private struct NapRow: View {
    let log: NapLog

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ViewThatFits(in: .horizontal) {
                HStack { labels }
                VStack(alignment: .leading) { labels }
            }
            if log.kind != .alarmTest { BreakBar(timeline: BreakTimeline(log: log), height: 14) }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var labels: some View {
        Text(log.start.formatted(.dateTime.day().month(.abbreviated).hour().minute())).lineLimit(1)
        Spacer(minLength: 8)
        Text(log.kind == .demo ? "Pretend nap" : title(of: log))
            .foregroundStyle(.secondary).lineLimit(1)
    }
}

private struct NapDetail: View {
    let log: NapLog
    let url: URL

    var body: some View {
        List {
            if log.kind != .alarmTest {
                Section {
                    BreakBar(timeline: BreakTimeline(log: log), height: 36).padding(.vertical, 8)
                    time("Lay down", log.start)
                    if let asleep = log.asleepSince, log.timeAsleep != nil { time("Fell asleep, about", asleep) }
                    if let woken = log.wokenAt { time(log.wakeReason == nil ? "Ended by you" : "Alarm", woken) }
                    time("Latest alarm", log.plan.latestWake)
                    if let backBy = log.plan.request.backBy { time("Back by", backBy) }
                }
            }
            Section("For testing") {
                if let slept = log.answers.slept { LabeledContent("Did you sleep?", value: slept.rawValue.capitalized) }
                if let feeling = log.answers.feeling {
                    LabeledContent("How you felt", value: feeling.rawValue.capitalized)
                }
                if log.kind == .nap, let share = log.checks.last(where: { !$0.isLate })?.share() {
                    LabeledContent("Motion recorded", value: "\(Int((share * 100).rounded()))%")
                }
                LabeledContent("Watch backup", value: log.watchBackupSet ? "Was on" : "Was off")
                LabeledContent("iPhone backup", value: log.phoneBackupSet ? "Was on" : "Was off")
                ShareLink("Share this log", item: url)
            }
        }
        .navigationTitle(title(of: log))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func time(_ label: String, _ date: Date) -> some View {
        LabeledContent(label, value: date.formatted(date: .omitted, time: .shortened)).monospacedDigit()
    }
}

// MARK: - Test tools

private struct ToolsView: View {
    let model: PhoneModel

    var body: some View {
        List {
            Section {
                if model.scheduled.isEmpty { Text("No backup alarm is set").foregroundStyle(.secondary) }
                ForEach(model.scheduled, id: \.self) { date in
                    Label("Set for \(date.formatted(date: .omitted, time: .shortened))", systemImage: "alarm")
                }
                Button("Turn off all backup alarms", role: .destructive) { model.cancelAll() }
                    .disabled(model.scheduled.isEmpty)
            } header: {
                Text("Backup alarms")
            } footer: {
                Text("To test properly, lock your iPhone and switch on silent mode.")
            }
            if !model.entries.isEmpty {
                Section("Nap logs") { ShareLink("Share all logs", items: model.entries.map(\.url)) }
            }
            Section { Text("This is a test version. Set a normal alarm too.").foregroundStyle(.secondary) }
        }
        .navigationTitle("Test tools")
        .navigationBarTitleDisplayMode(.inline)
    }
}
