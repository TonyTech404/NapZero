import Foundation

/// Nap logs and sleep hours are health data, so they should not end up in iCloud backups.
enum PrivateFiles {
    /// Apple keeps messages between the two apps here. The newest one can hold the hours slept.
    private static let messages = [
        URL.applicationSupportDirectory.appending(path: "com.apple.watchconnectivity"),
        URL.documentsDirectory.appending(path: "Inbox"),
    ]

    static func leaveMessagesOutOfBackups() {
        for folder in messages { folder.leaveOutOfBackups() }
    }
}

extension URL {
    /// Asks the system to skip this file or folder in backups. Apple calls it guidance, not a guarantee.
    /// Saving a file can clear the mark, so this is needed after every save.
    func leaveOutOfBackups() {
        var url = self
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? url.setResourceValues(values)
    }
}
