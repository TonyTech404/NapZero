import Foundation
import NapCore

/// Nap logs on the watch. The nap in progress is saved too, so a relaunch can pick it up.
enum LogStore {
    private static let folder = URL.documentsDirectory.appending(path: "Logs")
    private static let activeFile = URL.documentsDirectory.appending(path: "active.json")
    private static let sentKey = "sentLogs"

    static func saveActive(_ log: NapLog) {
        try? log.encoded().write(to: activeFile, options: .atomic)
    }

    static func loadActive() -> NapLog? {
        (try? Data(contentsOf: activeFile)).flatMap { try? NapLog.decoded(from: $0) }
    }

    static func clearActive() { try? FileManager.default.removeItem(at: activeFile) }

    @discardableResult
    static func save(_ log: NapLog) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = log.start.formatted(
            .verbatim(
                "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)_\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)",
                timeZone: .current, calendar: .init(identifier: .gregorian)
            ))
        let file = folder.appending(path: "\(stamp)_\(log.kind.rawValue)_\(log.id.uuidString.prefix(4)).json")
        try log.encoded().write(to: file, options: .atomic)
        UserDefaults.standard.set(sent.filter { $0 != file.lastPathComponent }, forKey: sentKey)
        return file
    }

    static func all() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    static func unsent() -> [URL] { all().filter { !sent.contains($0.lastPathComponent) } }

    static func markSent(_ file: URL) {
        UserDefaults.standard.set(sent + [file.lastPathComponent], forKey: sentKey)
    }

    static func forgetSent() { UserDefaults.standard.removeObject(forKey: sentKey) }

    private static var sent: [String] { UserDefaults.standard.stringArray(forKey: sentKey) ?? [] }
}
