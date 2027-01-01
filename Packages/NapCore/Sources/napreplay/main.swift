import Foundation
import NapCore

// Usage: swift run napreplay <log.json> [minutes of stillness]
let arguments = CommandLine.arguments
guard arguments.count >= 2 else {
    print("Usage: napreplay <log.json> [minutes of stillness]")
    exit(1)
}

do {
    let log = try NapLog.decoded(from: Data(contentsOf: URL(fileURLWithPath: arguments[1])))
    var settings = SleepEstimator.Settings()
    if arguments.count > 2, let minutes = Double(arguments[2]) { settings.stillTime = minutes * 60 }

    func clock(_ date: Date?) -> String { date?.formatted(date: .omitted, time: .standard) ?? "-" }
    func percent(_ value: Double?) -> String { value.map { "\(Int(($0 * 100).rounded()))%" } ?? "-" }

    print(
        "Nap \(log.start.formatted())\(log.kind == .nap ? "" : " (\(log.kind.rawValue))") on \(log.device), watchOS \(log.systemVersion)"
    )
    print("Planned session \(clock(log.plan.sessionStart)), latest wake \(clock(log.plan.latestWake))")
    print("Woken \(clock(log.wokenAt)) (\(log.wakeReason?.rawValue ?? "not woken by NapZero"))")
    print("You said: slept \(log.answers.slept?.rawValue ?? "-"), feeling \(log.answers.feeling?.rawValue ?? "-")")
    if let start = log.batteryAtStart, let end = log.batteryAtEnd {
        print("Battery used: \(percent(Double(start - end)))")
    }

    print("\nE1, recorded motion received (newest 3 minutes ignored, pass is 95%)")
    for check in log.checks {
        print("  \(check.isLate ? "read again later" : "minute \(Int(check.time / 60))"): \(percent(check.share()))")
    }

    var timeline = MotionTimeline()
    timeline.addLive(log.motion.samples)
    let end = (log.wokenAt ?? log.plan.latestWake).timeIntervalSince(log.start)
    let blocks = timeline.blocks(until: end)
    print("\nEstimate on the watch: \(log.estimate)")
    print("Estimate now:          \(SleepEstimator(settings: settings).estimate(blocks))")

    print("\nmin   samples  active s  breathing")
    for block in blocks {
        let minute = String(format: "%4.1f", block.start / 60)
        print(
            "\(minute)  \(String(format: "%7d  %8d  %9.2f", block.sampleCount, block.activeSeconds, block.breathing))")
    }

    print("\nEvents")
    for event in log.events { print("  \(clock(event.time))  \(event.name)\(event.detail.map { ": \($0)" } ?? "")") }
} catch {
    print("Could not read the log: \(error)")
    exit(1)
}
