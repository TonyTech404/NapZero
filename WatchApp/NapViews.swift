import NapCore
import SwiftUI

struct RootView: View {
    let controller: NapController
    @AppStorage("hasSeenSetup") private var hasSeenSetup = false

    var body: some View {
        switch controller.phase {
        // Not a sheet over the first screen: opening one while that screen takes the Digital Crown
        // crashed the app on watchOS 27.3.
        case .ready where !hasSeenSetup: WelcomeView { hasSeenSetup = true }
        case .ready: HomeView(controller: controller)
        case .waiting, .watching: RestingView(controller: controller)
        case .ringing: RingingView(controller: controller)
        case .finished: ResultView(controller: controller)
        case .problem(let problem): ProblemView(problem: problem, controller: controller)
        }
    }
}

// MARK: - Resting

struct RestingView: View {
    let controller: NapController
    @Environment(\.isLuminanceReduced) private var isDimmed
    @State private var isAsking = false

    var body: some View {
        GeometryReader { screen in
            ViewThatFits(in: .vertical) {
                content(timeSize: 56, bar: 16, spacing: 4)
                content(timeSize: 50, bar: 14, spacing: 2)
                content(timeSize: 42, bar: 12, spacing: 2)
                ScrollView { content(timeSize: 42, bar: 12, spacing: 4) }
            }
            .overlay(alignment: .topLeading) {
                // Sits beside the clock, where watchOS puts titles.
                Text("Rest now")
                    .font(.headline)
                    .foregroundStyle(Color.eyelid.opacity(isDimmed ? 0.65 : 1))
                    .frame(height: screen.safeAreaInsets.top, alignment: .center)
                    .padding(.leading, 14)
                    .offset(y: -screen.safeAreaInsets.top - 4)
                    // An overlay is read last, but this is the title.
                    .accessibilityAddTraits(.isHeader)
                    .accessibilitySortPriority(1)
            }
            .ignoresSafeArea(edges: .bottom)
        }
        .confirmationDialog("End this nap and turn off its alarms?", isPresented: $isAsking, titleVisibility: .visible)
        {
            Button("End nap", role: .destructive) { controller.stop() }
            Button("Keep resting", role: .cancel) {}
        }
    }

    private func content(timeSize: CGFloat, bar: CGFloat, spacing: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: spacing) {
            if let plan = controller.log?.plan {
                VStack(alignment: .leading, spacing: 0) {
                    Text(plan.detectsSleep ? "Alarm by" : "Alarm at").foregroundStyle(Color.label)
                    Text(plan.latestWake.clock)
                        .font(.system(size: timeSize, weight: .semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .foregroundStyle(isDimmed ? Color(white: 0.84) : .white)
                        .frame(height: timeSize - 2)
                        .padding(.leading, -3)
                }
                .accessibilityElement(children: .combine)
                BreakBar(timeline: BreakTimeline(plan: plan), height: bar, colors: isDimmed ? .dimmed : .normal)
            }
            BackupStatus(watch: controller.watchBackup, phone: controller.phoneBackup)
            Spacer(minLength: 0)
            Button("I'm awake") { isAsking = true }
                .buttonStyle(
                    WideButton(fill: isDimmed ? .cell.opacity(0.4) : .quietButton, text: isDimmed ? .secondary : .white)
                )
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }
}

/// Says a backup is on only after the system confirmed it.
private struct BackupStatus: View {
    let watch: NapController.Backup
    let phone: NapController.Backup

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).foregroundStyle(hasProblem ? Color.orange : .eyelid).fontWeight(.semibold)
                .accessibilityHidden(true)
            Text(text).foregroundStyle(hasProblem ? .white : Color.label)
        }
        .font(.footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement(children: .combine)
    }

    private var hasProblem: Bool { watch == .off || phone == .off }

    private var icon: String {
        if hasProblem { return "exclamationmark.triangle.fill" }
        return watch == .on && phone == .on ? "checkmark" : "hourglass"
    }

    private var text: String {
        switch (watch, phone) {
        case (.on, .on): "Both backups are on"
        case (.off, .off): "Both backups are off"
        case (.off, _): "Watch backup is off"
        case (_, .off): "iPhone backup is off"
        default: "Setting backups…"
        }
    }
}

// MARK: - Ringing

struct RingingView: View {
    let controller: NapController

    var body: some View {
        NavigationStack {
            TimelineView(.everyMinute) { context in
                let now = max(context.date, .now)
                ViewThatFits(in: .vertical) {
                    content(now, timeSize: 60)
                    content(now, timeSize: 42)
                    ScrollView { content(now, timeSize: 42) }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.eyelid, in: .rect(topLeadingRadius: 24, topTrailingRadius: 24))
            }
            .ignoresSafeArea(edges: [.bottom, .horizontal])
        }
    }

    private func content(_ now: Date, timeSize: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("Time to get up").font(.title3.weight(.semibold)).accessibilityAddTraits(.isHeader)
            Text(now.clock)
                .font(.system(size: timeSize, weight: .bold)).monospacedDigit()
                .frame(height: timeSize - 2)
                .padding(.leading, -3)
            Text(note(at: now))
            Spacer(minLength: 4)
            Button("Stop") { controller.stop() }
                .buttonStyle(WideButton(fill: .ink, text: .white, minHeight: 54))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .foregroundStyle(Color.ink)
        .padding(EdgeInsets(top: 10, leading: 10, bottom: 8, trailing: 10))
    }

    private func note(at now: Date) -> String {
        guard let backBy = controller.log?.plan.request.backBy else {
            if let asleep = controller.log?.timeAsleep { return "About \(wholeMinutes(asleep)) min asleep" }
            // Without this, an alarm after a nap with no sleep looks like a mistake.
            return controller.log?.kind == .alarmTest ? "" : "It's your latest time"
        }
        let left = wholeMinutes(backBy.timeIntervalSince(now))
        return left > 0 ? "\(left) min until \(backBy.clock)" : "Back by \(backBy.clock)"
    }
}

// MARK: - After the nap

/// What to say about a finished nap. Never claims more than an estimate.
struct NapResult {
    let title: String
    let detail: String
    let sawSleep: Bool

    init(_ log: NapLog) {
        let end = log.wokenAt ?? .now
        if log.kind == .alarmTest {
            title = "Alarm test done"
            detail = ""
            sawSleep = false
        } else if let asleep = log.timeAsleep, let since = log.asleepSince {
            title = "About \(wholeMinutes(asleep)) min"
            detail = "asleep, \(since.clock) to \(end.clock)"
            sawSleep = true
        } else {
            title = log.estimate == .unknown ? "Not sure you slept" : "No clear sleep"
            detail =
                log.wakeReason == nil
                ? "You ended the nap at \(end.clock)." : "So the alarm rang at \(end.clock), your latest time."
            sawSleep = false
        }
    }
}

struct ResultView: View {
    private enum Question { case slept, feeling }

    let controller: NapController
    @State private var answers = NapLog.Answers()
    @State private var question: Question?
    @State private var isLeaving = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 4) {
                    if let log = controller.log {
                        if isLeaving {
                            ProgressView("Saving…").frame(maxWidth: .infinity)
                        } else if log.kind == .alarmTest {
                            tapQuestion
                        } else {
                            // The second question gets the screen to itself, so it needs no scrolling.
                            if question == nil { summary(log) }
                            switch (log.kind, question ?? (NapResult(log).sawSleep ? .feeling : .slept)) {
                            case (.demo, _): Button("Done", action: leave).buttonStyle(.main).padding(.top, 8)
                            case (_, .slept): sleptQuestion
                            case (_, .feeling): feelingQuestion
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
            }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close", systemImage: "xmark", action: leave).disabled(isLeaving)
                }
            }
        }
    }

    private func summary(_ log: NapLog) -> some View {
        let result = NapResult(log)
        return VStack(alignment: .leading, spacing: 2) {
            Text(result.title).font(.title2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
            Text(result.detail).font(.footnote).foregroundStyle(Color.label)
            BreakBar(timeline: BreakTimeline(log: log), height: 12)
        }
        .accessibilityElement(children: .combine)
    }

    private var feelingQuestion: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("How do you feel?").font(.headline)
            HStack(alignment: .top, spacing: 0) {
                ForEach([NapLog.Answers.Feeling.groggy, .okay, .fresh], id: \.self) { feeling in
                    Button {
                        answers.feeling = feeling
                        next(after: .feeling)
                    } label: {
                        VStack(spacing: 2) {
                            FaceIcon(feeling: feeling).frame(width: 27, height: 27)
                                .frame(width: 41, height: 41)
                                .background(Color.quietButton, in: .circle)
                            Text(feeling.rawValue.capitalized).font(.caption2).lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var sleptQuestion: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Did you sleep?").font(.headline)
            HStack(spacing: 6) {
                slept("Yes", .yes)
                slept("No", .no)
            }
            slept("Not sure", .unsure)
        }
    }

    private func slept(_ title: String, _ value: NapLog.Answers.Slept) -> some View {
        Button(title) {
            answers.slept = value
            next(after: .slept)
        }
        .buttonStyle(.quiet)
    }

    /// Experiment E4: how many of the three faint taps could be felt.
    private var tapQuestion: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Alarm test done").font(.title3.weight(.semibold))
            Text("How many faint taps did you feel?").font(.footnote).foregroundStyle(Color.label)
            LazyVGrid(columns: [GridItem(spacing: 6), GridItem()], spacing: 6) {
                ForEach(0..<4) { count in
                    Button("\(count)") {
                        controller.note("faint taps felt", "\(count) of 3")
                        leave()
                    }
                    .buttonStyle(.quiet)
                }
            }
        }
    }

    private func next(after asked: Question) {
        switch asked {
        case .feeling where answers.slept == nil: question = .slept
        case .slept where answers.feeling == nil: question = .feeling
        default: leave()
        }
    }

    /// The log is only complete once its motion has been saved, so this waits for that.
    private func leave() {
        guard !isLeaving else { return }
        isLeaving = true
        Task {
            while controller.isSaving { try? await Task.sleep(for: .milliseconds(100)) }
            controller.answer(answers)
            controller.done()
        }
    }
}

// MARK: - Problems

struct ProblemView: View {
    let problem: NapController.Problem
    let controller: NapController

    private var title: String {
        switch problem {
        case .notEnoughTime: "No time to nap"
        case .mainAlarmFailed: "Main alarm stopped"
        case .notStopped: "Are you up?"
        }
    }

    private var message: String {
        let backup = controller.log?.nextBackup(after: .now)
        switch problem {
        case .notEnoughTime:
            return "Back by is too soon. Pick a later time."
        case .mainAlarmFailed:
            guard let backup else { return "No backup is set. Set a normal alarm now." }
            return "Your backup will still ring at \(backup.clock)."
        case .notStopped:
            guard let backup else { return "You didn't stop the alarm." }
            return "You didn't stop the alarm. Your backup rings at \(backup.clock)."
        }
    }

    var body: some View {
        // The button stays in view. Only very large text needs to scroll.
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .ignoresSafeArea(edges: .bottom)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(title, systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .labelStyle(WarningLabel())
            Text(message).foregroundStyle(Color.label)
            Spacer(minLength: 4)
            Button(controller.log == nil ? "OK" : "I'm awake") { controller.dismissProblem() }
                .buttonStyle(.main)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.bottom, 8)
    }
}

private struct WarningLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 6) {
            configuration.icon.foregroundStyle(.orange).accessibilityHidden(true)
            configuration.title.lineLimit(1).minimumScaleFactor(0.7)
        }
    }
}
