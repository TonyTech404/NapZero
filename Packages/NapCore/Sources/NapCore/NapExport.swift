import Foundation

/// A spreadsheet of finished naps. Times are estimates and there is no motion data in it.
public enum NapExport {
    private static let header = [
        "Date", "Lay down", "Fell asleep (about)", "Nap ended", "Minutes asleep (about)",
        "Minutes to fall asleep (about)", "Sleep goal (minutes)", "Back by", "Ended by", "Did you sleep?",
        "How you felt",
    ]

    /// Oldest nap first. Alarm tests and pretend naps are left out.
    public static func csv(_ logs: [NapLog], timeZone: TimeZone = .current) -> String {
        let rows = logs.filter { $0.kind == .nap }.sorted { $0.start < $1.start }.map { row($0, timeZone) }
        return ([header] + rows).map { $0.map(quoted).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    private static func row(_ log: NapLog, _ timeZone: TimeZone) -> [String] {
        func format(_ date: Date?, _ pattern: String) -> String {
            guard let date else { return "" }
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = timeZone
            formatter.dateFormat = pattern
            return formatter.string(from: date)
        }
        func minutes(_ seconds: TimeInterval?) -> String { seconds.map { String(Int(($0 / 60).rounded())) } ?? "" }
        let asleepSince = log.timeAsleep == nil ? nil : log.asleepSince
        return [
            format(log.start, "yyyy-MM-dd"), format(log.start, "HH:mm"), format(asleepSince, "HH:mm"),
            format(log.wokenAt, "HH:mm"), minutes(log.timeAsleep), minutes(asleepSince?.timeIntervalSince(log.start)),
            minutes(log.plan.request.sleepGoal), format(log.plan.request.backBy, "HH:mm"),
            log.wakeReason == nil ? "You" : "Alarm",
            log.answers.slept?.rawValue.capitalized ?? "", log.answers.feeling?.rawValue.capitalized ?? "",
        ]
    }

    private static func quoted(_ text: String) -> String {
        text.contains(where: { ",\"\r\n".contains($0) }) ? "\"\(text.replacing("\"", with: "\"\""))\"" : text
    }
}
