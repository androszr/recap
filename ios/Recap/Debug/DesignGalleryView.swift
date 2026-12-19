#if DEBUG
import SwiftUI

/// Every design-system piece side by side, with a pretend sound source.
struct DesignGalleryView: View {
    @State private var paused = false
    @State private var mode = RecordButton.Mode.idle
    @State private var hint = LanguageHint.pl

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                section("Colours") {
                    HStack {
                        swatch("recording", RecapColor.recording)
                        swatch("accent", RecapColor.accent)
                        swatch("surface", RecapColor.surface)
                        swatch("grouped", RecapColor.groupedSurface)
                    }
                }
                section("Type") {
                    Text("Title").font(.recapTitle)
                    Text("Headline").font(.recapHeadline)
                    Text("Body").font(.recapBody)
                    Text("Caption").font(.recapCaption)
                }
                section("Record button") {
                    RecapGlassGroup {
                        HStack(spacing: Space.xl) {
                            RecordButton(mode: mode) {
                                mode = mode == .idle ? .recording : .idle
                            }
                            RecordButton(mode: .recording) {}
                            RecordButton(mode: .paused) {}
                        }
                    }
                }
                section("Waveform") {
                    Toggle("Paused", isOn: $paused)
                    TimelineView(.periodic(from: .now, by: 1.0 / 15.0)) { context in
                        Waveform(level: Self.fakeLevel(at: context.date), isLive: !paused)
                    }
                }
                section("Timer") {
                    DurationText(seconds: 605)
                    DurationText(seconds: 3605)
                    DurationText(seconds: 59, style: .row)
                }
                section("Language") { LanguagePill(selection: $hint) }
                section("Status chips") {
                    ForEach(StatusChip.Kind.allCases, id: \.self) { StatusChip(kind: $0) }
                }
            }
            .padding(Space.l)
        }
        .navigationTitle("Design gallery")
    }

    private static func fakeLevel(at date: Date) -> Float {
        let t = Float(date.timeIntervalSinceReferenceDate)
        return min(max(0.5 + 0.35 * sin(t * 3) * sin(t * 0.7) + 0.15 * sin(t * 11), 0), 1)
    }

    private func swatch(_ name: String, _ color: Color) -> some View {
        VStack {
            RoundedRectangle(cornerRadius: Radius.chip).fill(color).frame(height: 40)
                .overlay(RoundedRectangle(cornerRadius: Radius.chip).stroke(RecapColor.separator))
            Text(name).font(.recapCaption)
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: Space.s) {
            Text(title).font(.recapHeadline).foregroundStyle(RecapColor.textSecondary)
            content()
        }
    }
}

#Preview { NavigationStack { DesignGalleryView() } }
#endif
