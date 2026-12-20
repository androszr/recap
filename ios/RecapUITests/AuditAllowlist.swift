import XCTest

/// Audit issues that are allowed to pass because a system-owned element raises them (status bar, keyboard,
/// system sheets, system section footers). At most three entries, each with its why; a screen's own element is
/// never listed here: fix it in the view instead.
enum AuditAllowlist {
    struct Entry {
        let type: XCUIAccessibilityAuditType
        let elementContains: String
        let because: String
    }

    static let entries: [Entry] = [
        // reason: the system's Siri tip card on the last first-run page lays out its own text
        Entry(type: .textClipped, elementContains: "Start a meeting", because: "system-owned SiriTipView"),
    ]

    /// True when the issue is on the list (the audit then ignores it).
    static func allows(_ issue: XCUIAccessibilityAuditIssue) -> Bool {
        entries.contains { entry in
            issue.auditType == entry.type && (issue.element?.label.contains(entry.elementContains) ?? false)
        }
    }
}
