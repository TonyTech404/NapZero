import AlarmKit
import NapCore
import SwiftUI
import WatchConnectivity

/// What the iPhone knows about the alarms and naps. Shared by the screens below.
@MainActor @Observable
final class PhoneModel {
    /// How many naps the free app lists. Older ones are kept, never deleted.
    static let freeNaps = 7

    struct Entry: Identifiable, Sendable {
        let url: URL
        let modified: Date?
        /// Missing if the file can't be read. It is still listed, so nothing disappears quietly.
        let log: NapLog?
        var id: URL { url }
    }

    private(set) var alarmPermission = BackupAlarm.permission
    private(set) var watchAppInstalled = false
    private(set) var entries: [Entry] = []
    private(set) var scheduled: [Date] = []
    private(set) var testMessage: String?

    var alarmsAllowed: Bool { alarmPermission == .authorized }

    /// Real naps, newest first. Files that can't be read count too.
    var naps: [Entry] { entries.filter { $0.log == nil || $0.log?.kind == .nap } }
    var tests: [Entry] { entries.filter { $0.log.map { $0.kind != .nap } ?? false } }
    var logs: [NapLog] { entries.compactMap(\.log) }

    func refresh() async {
        alarmPermission = BackupAlarm.permission
        scheduled = BackupAlarm.scheduled
        watchAppInstalled = WCSession.default.activationState == .activated && WCSession.default.isWatchAppInstalled
        let known = Dictionary(uniqueKeysWithValues: entries.map { ($0.url, $0) })
        entries = await Task.detached {
            PhoneLogs.all().map { url in
                let modified = try? url.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
                // Logs hold all the motion data, so each is read once and only its summary is kept.
                if let entry = known[url], entry.modified == modified { return entry }
                var log = (try? Data(contentsOf: url)).flatMap { try? NapLog.decoded(from: $0) }
                log?.motion = PackedMotion()
                return Entry(url: url, modified: modified, log: log)
            }
        }.value
        #if DEBUG
            if UserDefaults.standard.bool(forKey: "sampleNaps") { entries = SampleNaps.entries }
        #endif
    }

    func allowAlarms() async { alarmPermission = await BackupAlarm.requestPermission() }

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
    @State fileprivate var model = PhoneModel()
    @State private var isOffering = false

    var body: some View {
        NavigationStack {
            List {
                if ProStore.shared.isUnlocked, let advice = AdviceStore.shared.advice {
                    Section("Today") {
                        NavigationLink {
                            AdviceView()
                        } label: {
                            AdviceRow(advice: advice)
                        }
                    }
                }
                AlarmSection(model: model)
                Section("Your naps") {
                    if model.naps.isEmpty {
                        Text("Your naps show here after you finish one on your watch.").foregroundStyle(.secondary)
                    }
                    ForEach(model.naps.prefix(PhoneModel.freeNaps)) { NapLink(entry: $0) }
                    if model.naps.count > PhoneModel.freeNaps {
                        ProLink("All \(model.naps.count) naps", "list.bullet", isOffering: $isOffering) {
                            AllNapsView(model: model)
                        }
                    }
                }
                Section("Siesta Pro") {
                    ProLink("Nap advice", "bed.double.fill", isOffering: $isOffering) { AdviceView() }
                    ProLink("Trends and best length", "chart.bar.fill", isOffering: $isOffering) {
                        TrendsView(logs: model.logs)
                    }
                    ProLink("My breaks", "cup.and.saucer.fill", isOffering: $isOffering) { BreaksView() }
                    if ProStore.shared.isUnlocked {
                        ShareLink(
                            item: NapSpreadsheet(logs: model.logs), preview: SharePreview("Siesta naps.csv")
                        ) {
                            RowLabel("Export naps", "square.and.arrow.up")
                        }
                        .disabled(model.naps.isEmpty)
                        .opacity(model.naps.isEmpty ? 0.4 : 1)
                    } else {
                        LockedRow("Export naps", "square.and.arrow.up", isOffering: $isOffering)
                    }
                }
                Section {
                    NavigationLink(destination: PrivacyView.init) { RowLabel("Privacy", "hand.raised.fill") }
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
            .refreshable { await refresh() }
        }
        .tint(.accent)
        .fullScreenCover(isPresented: Binding(get: { !hasSeenWelcome }, set: { if !$0 { hasSeenWelcome = true } })) {
            WelcomeView {
                await model.allowAlarms()
                hasSeenWelcome = true
            }
        }
        .sheet(isPresented: $isOffering) { ProView() }
        .task { await model.refresh() }
        .task { await model.followAlarms() }
        .onChange(of: scenePhase) { _, phase in if phase == .active { Task { await refresh() } } }
        .onReceive(NotificationCenter.default.publisher(for: WatchLink.logsChanged).receive(on: RunLoop.main)) { _ in
            Task { await model.refresh() }
        }
    }
}

/// Opens a Pro screen, or the offer when it isn't unlocked.
private struct ProLink<Destination: View>: View {
    let title: String
    let icon: String
    @Binding var isOffering: Bool
    @ViewBuilder let destination: () -> Destination

    init(
        _ title: String, _ icon: String, isOffering: Binding<Bool>,
        @ViewBuilder destination: @escaping () -> Destination
    ) {
        self.title = title
        self.icon = icon
        _isOffering = isOffering
        self.destination = destination
    }

    var body: some View {
        if ProStore.shared.isUnlocked {
            NavigationLink(destination: destination) { RowLabel(title, icon) }
        } else {
            LockedRow(title, icon, isOffering: $isOffering)
        }
    }
}

private struct LockedRow: View {
    let title: String
    let icon: String
    @Binding var isOffering: Bool

    init(_ title: String, _ icon: String, isOffering: Binding<Bool>) {
        self.title = title
        self.icon = icon
        _isOffering = isOffering
    }

    var body: some View {
        Button {
            isOffering = true
        } label: {
            HStack {
                RowLabel(title, icon)
                Spacer()
                Image(systemName: "lock.fill").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityLabel("\(title), part of Siesta Pro")
    }
}

private struct RowLabel: View {
    let title: String
    let icon: String

    init(_ title: String, _ icon: String) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        Label {
            Text(title).foregroundStyle(Color.primary)
        } icon: {
            Image(systemName: icon).foregroundStyle(Color.accent)
        }
    }
}

extension ContentView {
    fileprivate func refresh() async {
        await model.refresh()
        await ProStore.shared.refresh()
        await AdviceStore.shared.refresh()
    }
}

private struct AlarmSection: View {
    @Environment(\.openURL) private var openURL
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
            } else if model.alarmPermission == .denied {
                // iOS asks only once. After a no, only Settings can turn alarms on.
                Button("Allow alarms in Settings") {
                    if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
                }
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
            if !model.tests.isEmpty { Section("Alarm tests") { ForEach(model.tests) { NapLink(entry: $0) } } }
            #if TEST_VERSION
                Section {
                    Toggle(
                        "Try Pro",
                        isOn: Binding(get: { ProStore.shared.isTrying }, set: { ProStore.shared.isTrying = $0 }))
                } footer: {
                    Text("Opens the Pro screens before they can be bought.")
                }
            #endif
            if !model.entries.isEmpty {
                Section("Nap logs") { ShareLink("Share all logs", items: model.entries.map(\.url)) }
            }
            Section { Text("This is a test version. Set a normal alarm too.").foregroundStyle(.secondary) }
        }
        .navigationTitle("Test tools")
        .navigationBarTitleDisplayMode(.inline)
    }
}
