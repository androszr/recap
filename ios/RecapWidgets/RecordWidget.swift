import SwiftUI
import WidgetKit

private struct RecordEntry: TimelineEntry {
    let date: Date
}

private struct RecordProvider: TimelineProvider {
    func placeholder(in context: Context) -> RecordEntry { RecordEntry(date: Date()) }
    func getSnapshot(in context: Context, completion: @escaping (RecordEntry) -> Void) { completion(RecordEntry(date: Date())) }
    func getTimeline(in context: Context, completion: @escaping (Timeline<RecordEntry>) -> Void) {
        completion(Timeline(entries: [RecordEntry(date: Date())], policy: .never))
    }
}

private struct RecordWidgetView: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        switch family {
        case .accessoryCircular:
            Image(systemName: "record.circle")
                .font(.title)
                .widgetAccentable()
                .accessibilityLabel("Start recording")
        case .accessoryRectangular:
            Label("Record", systemImage: "record.circle")
                .font(.headline)
                .widgetAccentable()
                .minimumScaleFactor(0.7)
                .accessibilityLabel("Start recording")
        default:
            VStack(spacing: 8) {
                Image(systemName: "record.circle.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(.red)
                    .accessibilityHidden(true)
                Text("Record")
                    .font(.headline)
                    .minimumScaleFactor(0.7)
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Start recording")
        }
    }
}

/// A Home Screen and Lock Screen button: one tap opens the app's own record link.
struct RecordWidget: Widget {
    static let kind = (Bundle.main.bundleIdentifier ?? "recap") + ".recordwidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: RecordProvider()) { _ in
            RecordWidgetView()
                .widgetURL(RecordLinks.recordURL(from: .widget))
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Record")
        .description("Opens the app and starts recording a meeting.")
        .supportedFamilies([.systemSmall, .accessoryCircular, .accessoryRectangular])
    }
}
