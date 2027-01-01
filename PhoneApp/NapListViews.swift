import CoreTransferable
import NapCore
import SwiftUI

/// Every real nap, by month. Part of Pro.
struct AllNapsView: View {
    let model: PhoneModel

    private var months: [(month: Date, naps: [PhoneModel.Entry])] {
        Dictionary(grouping: model.naps) { entry in
            Calendar.current.dateInterval(of: .month, for: entry.log?.start ?? .distantPast)?.start ?? .distantPast
        }
        .map { (month: $0.key, naps: $0.value) }
        .sorted { $0.month > $1.month }
    }

    var body: some View {
        List {
            ForEach(months, id: \.month) { month in
                Section(month.month.formatted(.dateTime.month(.wide).year())) {
                    ForEach(month.naps) { NapLink(entry: $0) }
                }
            }
        }
        .navigationTitle("All naps")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct NapSpreadsheet: Transferable {
    let logs: [NapLog]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { Data(NapExport.csv($0.logs).utf8) }
            .suggestedFileName("NapZero naps.csv")
    }
}

/// What to say about a finished nap. Never claims more than an estimate.
private func title(of log: NapLog) -> String {
    if log.kind == .alarmTest { return "Alarm test" }
    if let asleep = log.timeAsleep { return "About \(Int((asleep / 60).rounded())) min" }
    return log.estimate == .unknown ? "Not sure you slept" : "No clear sleep"
}

struct NapLink: View {
    let entry: PhoneModel.Entry

    var body: some View {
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
