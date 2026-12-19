import Foundation

/// How a meeting row is read aloud and which actions VoiceOver offers on it. Pure.
enum MeetingRowAccessibility {
    enum Action: Hashable { case delete, share }

    /// "Meeting, 14:05, 47 minutes, Polish, handed to OneDrive". The clock arrives already formatted with
    /// `.minute(.twoDigits)`; a recovered meeting says so.
    static func label(startText: String, duration: Int, language: String, status: String, recovered: Bool) -> String {
        var parts = ["Meeting", startText, DurationFormat.spoken(seconds: duration), language]
        if recovered { parts.append("recovered") }
        parts.append(status)
        return parts.joined(separator: ", ")
    }

    static func label(for row: MeetingRow) -> String {
        label(
            startText: row.startText, duration: row.duration,
            language: LanguagePill.name(row.languageHint),
            status: row.handoff.title.lowercased(), recovered: row.chip == .recovered)
    }

    static func actions(for row: MeetingRow) -> [Action] { [.delete, .share] }
}
