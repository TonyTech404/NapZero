import NapCore
import SwiftUI

struct HomeView: View {
    private enum Sheet: Identifiable {
        case sleep, backBy, more
        var id: Self { self }
    }

    let controller: NapController
    @State private var setup = NapSetup.shared
    @AppStorage("hasSeenSetup") private var hasSeenSetup = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var sheet: Sheet?
    @State private var crown = 0.0
    @FocusState private var isSleepFocused: Bool

    static let sleepOptions = SavedBreak.sleepOptions

    private var sleepMinutes: Int { setup.sleepMinutes }

    private var isLargeText: Bool { typeSize > .xLarge }

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                let plan = try? AlarmPlan(
                    NapRequest(
                        start: max(context.date, .now), sleepGoal: Double(sleepMinutes) * 60, backBy: setup.backBy)
                )
                // Tighter on small watches. Large text drops the bar, then scrolls.
                ViewThatFits(in: .vertical) {
                    if let advice = setup.advice(at: context.date) {
                        content(plan, spacing: 5, bar: 14, advice: advice)
                        content(plan, spacing: 2, bar: 10, advice: advice)
                    }
                    content(plan, spacing: 5, bar: 14)
                    content(plan, spacing: 2, bar: 10)
                    content(plan, spacing: 2, bar: nil)
                    ScrollView { content(plan, spacing: 5, bar: nil) }
                }
            }
            .ignoresSafeArea(edges: .bottom)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("More", systemImage: "line.3.horizontal") { sheet = .more }
                }
            }
        }
        .sheet(item: $sheet) { sheet in
            Group {
                switch sheet {
                case .sleep: SleepPicker(minutes: $setup.sleepMinutes)
                case .backBy: BackByPicker(setup: setup)
                case .more: MoreView(controller: controller)
                }
            }
            .screenCheck()
        }
        .sheet(isPresented: Binding(get: { !hasSeenSetup }, set: { if !$0 { hasSeenSetup = true } })) {
            WelcomeView { hasSeenSetup = true }
        }
        #if DEBUG
            .task { await controller.startFromLaunchArgument() }
        #endif
    }

    private func content(_ plan: AlarmPlan?, spacing: CGFloat, bar: CGFloat?, advice: NapAdvice? = nil) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            fields
            VStack(alignment: .leading, spacing: spacing) {
                Text(promise(plan))
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if plan?.detectsSleep != true {
                    Text(explanation(plan)).font(.footnote).foregroundStyle(Color.label)
                        .fixedSize(horizontal: false, vertical: true)
                } else if let plan, let bar {
                    BreakBar(timeline: BreakTimeline(plan: plan), height: bar)
                    if let advice {
                        Text("Slept about \(NapAdvice.hours(advice.sleptMinutes)), try \(advice.napMinutes) min")
                            .font(.footnote).foregroundStyle(Color.label).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
            }
            .padding(.horizontal, 4)
            .accessibilityElement(children: .combine)
            Spacer(minLength: 0)
            Button("Start nap") { controller.startNap() }
                .buttonStyle(.main)
                .handGestureShortcut(.primaryAction)
                .disabled(plan == nil)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
        .padding(.top, -5)
    }

    @ViewBuilder
    private var fields: some View {
        let layout = isLargeText ? AnyLayout(VStackLayout(spacing: 6)) : AnyLayout(HStackLayout(spacing: 6))
        layout {
            Field(title: "Sleep", value: "\(sleepMinutes)", unit: "min", isWide: isLargeText, isFocused: isSleepFocused)
                .focusable()
                .focused($isSleepFocused)
                .digitalCrownRotation(
                    $crown, from: 0, through: Double(Self.sleepOptions.count - 1), by: 1,
                    sensitivity: .low, isContinuous: false, isHapticFeedbackEnabled: true
                )
                .onTapGesture { sheet = .sleep }
                .accessibilityElement()
                .accessibilityLabel("Sleep")
                .accessibilityValue("\(sleepMinutes) minutes")
                .accessibilityAddTraits(.isButton)
                .accessibilityAdjustableAction { direction in
                    crown = min(Double(Self.sleepOptions.count - 1), max(0, crown + (direction == .increment ? 1 : -1)))
                }
            Button {
                sheet = .backBy
            } label: {
                Field(title: "Back by", value: setup.backBy?.clock ?? "Not set", isWide: isLargeText)
            }
            .buttonStyle(.plain)
        }
        .onAppear {
            crown = Double(Self.sleepOptions.firstIndex(of: sleepMinutes) ?? 2)
            isSleepFocused = true
        }
        .onChange(of: crown) { setup.sleepMinutes = Self.sleepOptions[Int(crown.rounded())] }
        .onChange(of: sleepMinutes) { _, minutes in
            if let index = Self.sleepOptions.firstIndex(of: minutes), index != Int(crown.rounded()) {
                crown = Double(index)
            }
        }
    }

    private func promise(_ plan: AlarmPlan?) -> String {
        guard let plan else { return "No time to nap" }
        return "Alarm \(plan.detectsSleep ? "by" : "at") \(plan.latestWake.clock)"
    }

    private func explanation(_ plan: AlarmPlan?) -> String {
        plan == nil ? "Back by is too soon. Pick a later time." : "Too short to wait until you sleep."
    }
}

private struct Field: View {
    let title: String
    let value: String
    var unit = ""
    let isWide: Bool
    var isFocused = false

    var body: some View {
        let layout =
            isWide
            ? AnyLayout(HStackLayout(alignment: .firstTextBaseline))
            : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
        layout {
            Text(title).font(isWide ? .body : .footnote).foregroundStyle(Color.label)
            if isWide { Spacer(minLength: 4) }
            Text(
                "\(Text(value).font(.title3.weight(.semibold)))\(Text(unit.isEmpty ? "" : " \(unit)").font(.footnote.weight(.medium)))"
            )
            .monospacedDigit()
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .background(Color.cell, in: .rect(cornerRadius: 14))
        .overlay { if isFocused { RoundedRectangle(cornerRadius: 14).strokeBorder(Color.eyelid, lineWidth: 2) } }
        .contentShape(.rect(cornerRadius: 14))
    }
}

private struct SleepPicker: View {
    @Binding var minutes: Int
    @Environment(\.dismiss) private var dismiss

    /// A rough guide from small lab studies. Sources are in docs/RESEARCH.md.
    private var hint: String {
        switch minutes {
        case ...10: "Back to work fast"
        case ...15: "Less groggy after"
        case ...20: "Good for most breaks"
        case ...25: "A little more rest"
        case ...30: "May feel groggy first"
        case ...45: "Likely groggy at first"
        case ...60: "Often the groggiest"
        default: "To catch up on sleep"
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                Picker("Sleep", selection: $minutes) {
                    ForEach(HomeView.sleepOptions, id: \.self) { Text("\($0) min").tag($0) }
                }
                .pickerStyle(.wheel)
                .labelsHidden()
                .accessibilityHint(hint)
                Text(hint)
                    .font(.footnote)
                    .foregroundStyle(Color.label)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .accessibilityHidden(true)
                Button("Done") { dismiss() }.buttonStyle(.main)
            }
            .padding(.horizontal, 8)
            .navigationTitle("Sleep")
        }
    }
}

private struct BackByPicker: View {
    let setup: NapSetup
    @Environment(\.dismiss) private var dismiss
    @State private var choice: Date

    init(setup: NapSetup) {
        self.setup = setup
        // Starts about 45 minutes from now, on a round five minutes.
        let soon = Date.now.addingTimeInterval(45 * 60).timeIntervalSinceReferenceDate
        _choice = State(
            initialValue: setup.backBy ?? Date(timeIntervalSinceReferenceDate: (soon / 300).rounded(.up) * 300))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                DatePicker("Back by", selection: $choice, displayedComponents: .hourAndMinute)
                HStack(spacing: 8) {
                    Button("None") {
                        setup.setBackBy(nil)
                        dismiss()
                    }.buttonStyle(.quiet)
                    Button("Set") {
                        setup.setBackBy(choice)
                        dismiss()
                    }.buttonStyle(.main)
                }
            }
            .padding(.horizontal, 8)
            .navigationTitle("Back by")
        }
    }
}

struct MoreView: View {
    let controller: NapController
    private let setup = NapSetup.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if let advice = setup.advice(at: .now) {
                    Button {
                        setup.use(advice)
                        dismiss()
                    } label: {
                        InfoRow(
                            icon: "bed.double.fill", title: "Try \(advice.napMinutes) min",
                            detail: "You slept about \(NapAdvice.hours(advice.sleptMinutes))")
                    }
                }
                if !setup.breaks.isEmpty {
                    Section("My breaks") {
                        ForEach(setup.breaks) { saved in
                            Button {
                                setup.use(saved)
                                dismiss()
                            } label: {
                                InfoRow(
                                    icon: "cup.and.saucer.fill", title: saved.name,
                                    detail: "\(saved.breakMinutes) min, sleep \(saved.sleepMinutes)")
                            }
                        }
                    }
                }
                Button {
                    start(controller.startAlarmTest)
                } label: {
                    InfoRow(icon: "alarm", title: "Try the alarm", detail: "Rings in 1 min")
                }
                Button {
                    start(controller.startDemo)
                } label: {
                    InfoRow(icon: "play.fill", title: "Pretend nap", detail: "Wakes you in 1 min")
                }
                NavigationLink {
                    SetupView()
                } label: {
                    InfoRow(icon: "checkmark", title: "Check alarms", detail: "Watch and iPhone")
                }
                NavigationLink {
                    LastNapsView()
                } label: {
                    InfoRow(icon: "list.bullet", title: "Last naps", detail: "")
                }
                Text("This is a test version. Set a normal alarm too.")
                    .font(.footnote).foregroundStyle(Color.label).listRowBackground(Color.clear)
            }
            .navigationTitle("More")
        }
    }

    private func start(_ nap: () -> Void) {
        dismiss()
        nap()
    }
}

private struct LastNapsView: View {
    @State private var naps: [NapLog]?

    var body: some View {
        List {
            if let naps {
                if naps.isEmpty { Text("Your naps show here.").foregroundStyle(Color.label) }
                ForEach(naps) { log in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(NapResult(log).title)
                        Text(log.start.formatted(date: .abbreviated, time: .shortened)).font(.footnote).foregroundStyle(
                            Color.label)
                        BreakBar(timeline: BreakTimeline(log: log), height: 10)
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Last naps")
        .task {
            // Logs hold all the motion data, so only a few are read, away from the screen's thread.
            naps = await Task.detached {
                LogStore.all().lazy.filter { !$0.lastPathComponent.contains("_alarmTest_") }.prefix(5)
                    .compactMap { (try? Data(contentsOf: $0)).flatMap { try? NapLog.decoded(from: $0) } }
            }.value
        }
    }
}
