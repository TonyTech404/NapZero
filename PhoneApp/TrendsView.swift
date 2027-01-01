import Charts
import NapCore
import SwiftUI

/// How long the user sleeps, how fast they fall asleep and which nap length suits them.
struct TrendsView: View {
    private enum Range: String, CaseIterable, Identifiable {
        case month = "Month"
        case halfYear = "6 months"
        case year = "Year"
        var id: Self { self }

        var unit: Calendar.Component {
            switch self {
            case .month: .day
            case .halfYear: .weekOfYear
            case .year: .month
            }
        }

        var first: Date {
            let calendar = Calendar.current
            let back =
                switch self {
                case .month: calendar.date(byAdding: .day, value: -29, to: .now)
                case .halfYear: calendar.date(byAdding: .weekOfYear, value: -25, to: .now)
                case .year: calendar.date(byAdding: .month, value: -11, to: .now)
                }
            return calendar.dateInterval(of: unit, for: back ?? .now)?.start ?? .now
        }

        /// Dates to write under the chart, each in the middle of its bar and clear of the edges.
        var labels: [Date] {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            let thisMonth = calendar.dateInterval(of: .month, for: .now)?.start ?? today
            return switch self {
            case .month: [24, 17, 10, 3].map { today.addingTimeInterval((0.5 - $0) * 86_400) }
            case .halfYear: [-5, -3, -1].compactMap { calendar.date(byAdding: .month, value: $0, to: thisMonth) }
            case .year:
                [-10, -7, -4, -1].compactMap {
                    calendar.date(byAdding: .month, value: $0, to: thisMonth)?.addingTimeInterval(15 * 86_400)
                }
            }
        }
    }

    let logs: [NapLog]
    @State private var range = Range.month

    var body: some View {
        let first = range.first
        let stats = NapStats(logs, since: first, by: range.unit)
        List {
            Section {
                Picker("Show", selection: $range) {
                    ForEach(Range.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if stats.naps == 0 {
                Text("No naps with clear sleep in this time yet.").foregroundStyle(.secondary)
            } else {
                Section {
                    TrendChart(
                        title: "Time asleep", average: stats.minutesAsleep, periods: stats.periods,
                        value: \.minutesAsleep, unit: range.unit, first: first, labels: range.labels)
                }
                Section {
                    TrendChart(
                        title: "Time to fall asleep", average: stats.minutesToFallAsleep, periods: stats.periods,
                        value: \.minutesToFallAsleep, unit: range.unit, first: first, labels: range.labels)
                } footer: {
                    Text("Estimated from how still your wrist was. Naps without clear sleep are left out.")
                }
            }
            BestLengthSection(best: BestLength(logs))
        }
        .listSectionSpacing(16)
        .contentMargins(.top, 8, for: .scrollContent)
        .navigationTitle("Trends")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// One measure, one color. Tap or drag to read a bar.
private struct TrendChart: View {
    let title: String
    let average: Double?
    let periods: [NapStats.Period]
    let value: KeyPath<NapStats.Period, Double>
    let unit: Calendar.Component
    let first: Date
    let labels: [Date]
    @State private var selection: Date?
    @Environment(\.dynamicTypeSize) private var textSize

    /// At very large text sizes, every other date, so they don't run into each other.
    private var shownLabels: [Date] {
        guard textSize.isAccessibilitySize, labels.count > 3 else { return labels }
        return labels.enumerated().filter { $0.offset.isMultiple(of: 2) }.map(\.element)
    }

    private var selected: NapStats.Period? {
        guard let selection, let slot = Calendar.current.dateInterval(of: unit, for: selection) else { return nil }
        return periods.first { slot.contains($0.start) && $0.start < slot.end }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline).foregroundStyle(.secondary)
                Text("About \(Int(((selected?[keyPath: value] ?? average) ?? 0).rounded())) min").font(.title2.bold())
                Text(caption).font(.subheadline).foregroundStyle(.secondary)
            }
            .accessibilityElement(children: .combine)
            Chart(periods) { period in
                BarMark(
                    x: .value("Date", period.start, unit: unit), y: .value("Minutes", period[keyPath: value]),
                    width: .ratio(0.7)
                )
                .clipShape(.rect(topLeadingRadius: 4, topTrailingRadius: 4))
                .foregroundStyle(
                    BreakBarColors.normal.asleep.opacity(selected == nil || selected?.id == period.id ? 1 : 0.35)
                )
                .accessibilityLabel(describe(period))
                .accessibilityValue("About \(Int(period[keyPath: value].rounded())) minutes")
            }
            .chartXSelection(value: $selection)
            .chartXScale(domain: first...(Calendar.current.dateInterval(of: unit, for: .now)?.end ?? .now))
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) {
                    AxisGridLine()
                    AxisValueLabel()
                }
            }
            .chartXAxis {
                AxisMarks(values: shownLabels) {
                    AxisValueLabel(
                        format: unit == .day ? .dateTime.day().month(.abbreviated) : .dateTime.month(.abbreviated),
                        anchor: .top)
                }
            }
            .frame(height: 150)
        }
        .padding(.vertical, 6)
    }

    private var caption: String {
        guard let selected else {
            let naps = periods.reduce(0) { $0 + $1.naps }
            return naps == 1 ? "1 nap" : "Average of \(naps) naps"
        }
        return describe(selected)
    }

    private func describe(_ period: NapStats.Period) -> String {
        let naps = period.naps == 1 ? "1 nap" : "\(period.naps) naps"
        return switch unit {
        case .month: "\(period.start.formatted(.dateTime.month(.wide).year())), \(naps)"
        case .weekOfYear: "Week of \(period.start.formatted(.dateTime.day().month(.abbreviated))), \(naps)"
        default: "\(period.start.formatted(.dateTime.weekday().day().month(.abbreviated))), \(naps)"
        }
    }
}

private struct BestLengthSection: View {
    let best: BestLength

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title2.bold())
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
            ForEach(best.lengths) { length in
                LabeledContent("About \(length.minutes) min") {
                    Text("Fresh after \(length.fresh) of \(length.naps)").monospacedDigit()
                }
            }
        } header: {
            Text("Best nap length")
        } footer: {
            if !best.lengths.isEmpty {
                Text("From your own answers, so it can change as you nap more. This isn't medical advice.")
            }
        }
    }

    private var title: String {
        switch best.answer {
        case .best(let minutes): "About \(minutes.map(String.init).formatted(.list(type: .or))) min"
        case .tooClose: "No clear winner"
        case .notEnoughNaps: "Not enough naps yet"
        }
    }

    private var detail: String {
        switch best.answer {
        case .best(let minutes):
            minutes.count == 1 ? "You feel best after this length so far." : "You feel best after these lengths so far."
        case .tooClose: "You feel about the same after each length."
        case .notEnoughNaps:
            "Say how you feel after at least \(BestLength.napsNeeded) naps at two different lengths."
        }
    }
}
