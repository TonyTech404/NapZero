import Foundation
import NapCore

/// Nap logs on the watch. The nap in progress is saved too, so a relaunch can pick it up.
struct LogStore {
    static let shared = LogStore(root: .documentsDirectory)

    /// The tests use their own folder, so they can never touch a real nap.
    let root: URL
    private var folder: URL { root.appending(path: "Logs") }
    private var activeFile: URL { root.appending(path: "active.json") }
    private static let sentKey = "sentLogs"

    func saveActive(_ log: NapLog) {
        try? log.encoded().write(to: activeFile, options: .atomic)
        activeFile.leaveOutOfBackups()
    }

    func loadActive() -> NapLog? {
        (try? Data(contentsOf: activeFile)).flatMap { try? NapLog.decoded(from: $0) }
    }

    func clearActive() { try? FileManager.default.removeItem(at: activeFile) }

    @discardableResult
    func save(_ log: NapLog) throws -> URL {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let stamp = log.start.formatted(
            .verbatim(
                "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)_\(hour: .twoDigits(clock: .twentyFourHour, hourCycle: .zeroBased))\(minute: .twoDigits)",
                timeZone: .current, calendar: .init(identifier: .gregorian)
            ))
        let file = folder.appending(path: "\(stamp)_\(log.kind.rawValue)_\(log.id.uuidString.prefix(4)).json")
        try log.encoded().write(to: file, options: .atomic)
        folder.leaveOutOfBackups()
        UserDefaults.standard.set(sent.filter { $0 != file.lastPathComponent }, forKey: Self.sentKey)
        return file
    }

    /// For logs saved by older versions.
    func leaveOutOfBackups() {
        folder.leaveOutOfBackups()
        PrivateFiles.leaveMessagesOutOfBackups()
    }

    func all() -> [URL] {
        ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [])
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    func unsent() -> [URL] { all().filter { !sent.contains($0.lastPathComponent) } }

    func markSent(_ file: URL) {
        UserDefaults.standard.set(sent + [file.lastPathComponent], forKey: Self.sentKey)
    }

    func forgetSent() { UserDefaults.standard.removeObject(forKey: Self.sentKey) }

    private var sent: [String] { UserDefaults.standard.stringArray(forKey: Self.sentKey) ?? [] }
}
