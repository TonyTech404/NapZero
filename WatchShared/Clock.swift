import Foundation

extension Date {
    /// "5:13", or "17:13" on a 24-hour watch. Leaves out AM and PM to stay short, like the watch's own clock.
    var clock: String {
        var text = formatted(Date.FormatStyle(date: .omitted, time: .shortened).attributedStyle)
        for run in text.runs.reversed() where run[AttributeScopes.FoundationAttributes.DateFieldAttribute.self] == .amPM
        { text.removeSubrange(run.range) }
        return String(text.characters).trimmingCharacters(in: .whitespaces)
    }
}
