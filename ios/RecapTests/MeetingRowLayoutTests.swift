import SwiftUI
import Testing
import UIKit
@testable import Recap

/// A meeting row must never be taller than its parts stacked one per line: a status chip squeezed to one letter per
/// line, or a time broken in the middle of its number, is taller than the same piece rendered alone.
/// Uses only symbols that exist before the row's flow layout, so it also runs against the old row.
@MainActor
struct MeetingRowLayoutTests {
    /// 294 = a row of an inset-grouped list with its chevron on a 402 pt iPhone 17; 361 = the matrix's width.
    static let listRowWidths: [CGFloat] = [294, 361, 244]

    private func row(_ title: String, chip: MeetingRow.Chip, handoff: HandoffStatus) -> MeetingRow {
        var row = MeetingRow(
            id: UUID(), title: title, startText: "09:57", dateText: "Saturday, December 19, 2026", duration: 905,
            languageHint: .pl, chip: chip, audioURL: URL(filePath: "/tmp/recap-check/audio.m4a"), gaps: [])
        row.handoff = handoff
        return row
    }

    private var rows: [MeetingRow] {
        [
            row("Standup", chip: .recovered, handoff: .savedOnPhone),
            row("Recovered call", chip: .recovered, handoff: .failed(.transient)),
            row("Standup", chip: .recorded, handoff: .handedToOneDrive),
        ]
    }

    private func height<V: View>(_ view: V, width: CGFloat, _ variant: ScreenCheck.Variant) -> CGFloat {
        ScreenCheck.render(view, width: width, variant: variant).size.height
    }

    private func scrollView(in view: UIView) -> UIScrollView? {
        if let found = view as? UICollectionView { return found }
        if let found = view as? UITableView { return found }
        for child in view.subviews { if let found = scrollView(in: child) { return found } }
        return nil
    }

    private func cellHeight(in scroll: UIScrollView) -> CGFloat? {
        if let collection = scroll as? UICollectionView { return collection.visibleCells.first?.frame.height }
        if let table = scroll as? UITableView { return table.visibleCells.first?.frame.height }
        return nil
    }

    /// The row's height inside a real inset-grouped `List` hosted in a window (its cell proposes sizes the way the app's
    /// list does; plain `ImageRenderer` never reproduced the squeezed chips). `listWidth` is the whole list's width.
    private func listRowHeight(_ row: MeetingRow, listWidth: CGFloat, _ variant: ScreenCheck.Variant) -> CGFloat {
        let list = List { MeetingRowView(row: row) }
            .listStyle(.insetGrouped)
            .environment(\.colorScheme, variant.colorScheme)
            .dynamicTypeSize(variant.dynamicTypeSize)
        let host = UIHostingController(rootView: list)
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: listWidth, height: 2000))
        window.rootViewController = host
        window.makeKeyAndVisible()
        var found: CGFloat?
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline, found == nil {
            RunLoop.current.run(until: Date().addingTimeInterval(0.05))
            host.view.layoutIfNeeded()
            if let scroll = scrollView(in: host.view) { found = cellHeight(in: scroll) }
        }
        window.isHidden = true
        #expect(found != nil, "the hosted list never showed the row")
        return found ?? 0
    }

    @Test func rowIsNeverTallerThanItsPartsStacked() {
        var failures: [String] = []
        for row in rows {
            for width in Self.listRowWidths {
                for variant in ScreenCheck.standard {
                    var parts: [CGFloat] = [
                        height(Text(row.title).font(.recapHeadline), width: width, variant),
                        height(Text(row.startText).font(.recapBody), width: width, variant),
                        height(DurationText(seconds: row.duration, style: .row), width: width, variant),
                        height(
                            Text(LanguagePill.short(row.languageHint)).font(.recapChip)
                                .padding(.horizontal, Space.s).padding(.vertical, Space.xxs),
                            width: width, variant),
                    ]
                    if row.chip == .recovered {
                        parts.append(height(StatusChip(kind: row.statusKind), width: width, variant))
                    }
                    parts.append(height(StatusChip(kind: row.handoff.chipKind), width: width, variant))
                    let bound = parts.reduce(0, +) + CGFloat(parts.count) * Space.s + 2 * Space.xs + 2
                    let rendered = height(MeetingRowView(row: row), width: width, variant)
                    // At the largest size the list's own cell chrome is wider than the 294 pt the parts are measured at,
                    // so the hosted list is used at the default size, where the chips were squeezed.
                    let inList = variant.dynamicTypeSize == .large ? listRowHeight(row, listWidth: width + 108, variant) : 0
                    let actual = max(rendered, inList)
                    if actual > bound {
                        failures.append("\(row.title) \(row.chip) \(row.handoff) @\(width) [\(variant.name)]: row \(actual) > parts \(bound)")
                    }
                }
            }
        }
        #expect(failures.isEmpty, "\(failures)")
    }

    @Test func chipsAreOneLineAtTheDefaultSize() {
        let variant = ScreenCheck.standard[0]
        for kind in StatusChip.Kind.allCases {
            let narrow = height(StatusChip(kind: kind), width: 294, variant)
            let wide = height(StatusChip(kind: kind), width: 2000, variant)
            #expect(narrow <= wide * 1.5, "\(kind): \(narrow) at 294 vs \(wide) on one line")
        }
    }
}
