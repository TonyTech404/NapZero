import Foundation
import NapCore

// Scores sleep detection against a sleep lab.
// Data: https://physionet.org/content/sleep-accel/1.0.0/ (Walch, 2019, ODC-By 1.0)
// Usage: swift run -c release napbench <dataset folder>
guard CommandLine.arguments.count == 2 else {
    print("Usage: napbench <dataset folder>")
    exit(1)
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let nights = try await withThrowingTaskGroup(of: LabNight?.self) { group in
    for id in try LabNight.ids(in: folder) { group.addTask { try LabNight(id: id, folder: folder) } }
    var nights: [LabNight] = []
    for try await night in group { if let night { nights.append(night) } }
    return nights.sorted { $0.id < $1.id }
}
let trials = nights.flatMap { NapTrial.all(in: $0) }

func median(_ values: [Double]) -> Double {
    guard !values.isEmpty else { return .nan }
    let sorted = values.sorted()
    return (sorted[(sorted.count - 1) / 2] + sorted[sorted.count / 2]) / 2
}

func percent(_ values: [Double], where test: (Double) -> Bool) -> String {
    "\(Int((Double(values.count(where: test)) / Double(max(1, values.count)) * 100).rounded()))%"
}

func row(_ cells: [String]) -> String {
    cells.enumerated().map { $0.element.padding(toLength: $0.offset == 0 ? 24 : 12, withPad: " ", startingAt: 0) }
        .joined()
}

/// The simple answer any detection has to beat: everyone falls asleep after 10 minutes.
func fixedGuess(_ blocks: [MotionBlock]) -> SleepEstimate { .asleep(since: 10 * 60, confidence: .low) }

var noSettling = SleepEstimator.Settings()
noSettling.settleTime = 0
let methods: [(name: String, estimate: ([MotionBlock]) -> SleepEstimate)] = [
    ("NapZero", SleepEstimator().estimate),
    ("From the first still", SleepEstimator(settings: noSettling).estimate),
    ("Fixed 10 min guess", fixedGuess),
]

print("\(nights.count) nights, pretend 20-minute naps. Misses are minutes from the right alarm time.")
for (name, group) in [
    ("Bedtime", trials.filter(\.isBedtime)), ("Waking in the night", trials.filter { !$0.isBedtime }),
] {
    let latency = median(group.map { Double($0.onset) / 2 })
    print("\n\(name): \(group.count) naps, asleep after \(latency) min (median)")
    print(row(["", "Average", "Median", "Within 5", "5+ early", "5+ late", "Real sleep"]))
    for method in methods {
        let results = group.map { $0.run(method.estimate) }
        let errors = results.map(\.alarmError)
        let average = errors.reduce(0) { $0 + abs($1) } / Double(max(1, errors.count))
        print(
            row([
                method.name, String(format: "%.1f", average), String(format: "%.1f", median(errors.map(abs))),
                percent(errors) { abs($0) <= 5 }, percent(errors) { $0 < -5 }, percent(errors) { $0 > 5 },
                String(format: "%.1f", median(results.map(\.realSleep))),
            ]))
    }
}
