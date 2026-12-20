import AppIntents
import SwiftUI

/// The first-run pages. Lays out only; the logic is `OnboardingModel`.
struct OnboardingView: View {
    @Bindable var model: OnboardingModel

    var body: some View {
        TabView(selection: Binding(get: { model.index }, set: { model.select($0) })) {
            ForEach(Array(model.pages.enumerated()), id: \.element) { position, page in
                OnboardingPageView(page: page, model: model)
                    .tag(position)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .always))
        .indexViewStyle(.page(backgroundDisplayMode: .interactive))
        .background(RecapColor.groupedSurface.ignoresSafeArea())
        .sensoryFeedback(.selection, trigger: model.index)
        .sensoryFeedback(.success, trigger: model.completed)
        .onAppear { Analytics.track("screen_viewed", ["screen": "onboarding"]) }
    }
}

/// One page: a large symbol, a title and a glass card, with the primary button under it.
struct OnboardingPageView: View {
    let page: OnboardingPage
    var model: OnboardingModel

    var body: some View {
        if page == .oneDrive {
            ScrollView { OnboardingPageContent(page: page, model: model) }
        } else {
            // The buttons stay pinned in the bottom third while the text scrolls above them.
            ScrollView { OnboardingPageContent(page: page, model: model, showsActions: false) }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    OnboardingPageContent(page: page, model: model, onlyActions: true)
                }
        }
    }
}

/// A page without its scroll container, which is what the screen checks render (`ImageRenderer` skips scroll views).
struct OnboardingPageContent: View {
    let page: OnboardingPage
    var model: OnboardingModel
    /// False when the buttons are pinned below the scroll view by `OnboardingPageView`.
    var showsActions = true
    /// True for the pinned copy: just the buttons.
    var onlyActions = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openURL) private var openURL
    @Environment(OneDriveFolderModel.self) private var folderModel: OneDriveFolderModel?

    var body: some View {
        if page == .oneDrive {
            OneDriveSetupPage(folder: folderModel ?? OneDriveFolderModel.inert(), onAdvance: { model.advance() })
        } else if onlyActions {
            VStack(spacing: Space.s) { actions }
                .padding(.horizontal, Space.xl)
                .padding(.top, Space.m)
                .padding(.bottom, Space.hero)
                .frame(maxWidth: .infinity)
                .background(RecapColor.groupedSurface)
        } else {
            standardPage
        }
    }

    private var standardPage: some View {
            VStack(spacing: Space.xl) {
                Image(systemName: symbol)
                    .font(.system(size: 72, weight: .regular))
                    .foregroundStyle(RecapColor.accent)
                    .symbolEffect(.bounce, value: reduceMotion ? 0 : model.index)
                    .padding(.top, Space.hero)
                    .accessibilityHidden(true)
                Text(title)
                    .font(.recapTitle)
                    .multilineTextAlignment(.center)
                    .accessibilityAddTraits(.isHeader)
                    .accessibilityHint("Page \(model.index + 1) of \(model.pages.count)")
                GlassEffectContainer(spacing: Space.l) {
                    card
                        .padding(Space.l)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Radius.card))
                }
                if showsActions { actions }
            }
            .padding(.horizontal, Space.xl)
            .padding(.bottom, showsActions ? Space.hero + Space.xl : Space.xl)
    }

    private var symbol: String {
        switch page {
        case .welcome: "waveform.badge.mic"
        case .microphone: "mic.fill"
        case .startAnywhere: "switch.2"
        case .oneDrive: "folder"
        }
    }

    private var title: String {
        switch page {
        case .welcome: "Record every meeting with one tap"
        case .microphone: "Allow the microphone"
        case .startAnywhere: "Start without opening the app"
        case .oneDrive: OneDriveOnboardingContent.make(route: HandoffPolicy.mainRoute).title
        }
    }

    @ViewBuilder private var card: some View {
        switch page {
        case .welcome:
            VStack(alignment: .leading, spacing: Space.m) {
                Text("Audio stays on this iPhone until it is handed on.")
                    .font(.recapBody)
                Text("The audio goes to your OneDrive at Microsoft.")
                    .font(.recapBody)
                Text("Everyone in the room is recorded. Tell people before you start.")
                    .font(.recapHeadline)
            }
        case .microphone:
            VStack(alignment: .leading, spacing: Space.m) {
                Text("\(Bundle.main.displayName) needs the microphone to record your meetings. Nothing else is asked.")
                    .font(.recapBody)
                if model.micStatus == .denied {
                    Text("Microphone access is off. You can turn it on in the iPhone's Settings.")
                        .font(.recapHeadline)
                } else if model.micStatus == .granted {
                    Label("Microphone allowed", systemImage: "checkmark.circle.fill")
                        .font(.recapHeadline)
                }
            }
        case .oneDrive:
            EmptyView()
        case .startAnywhere:
            VStack(alignment: .leading, spacing: Space.l) {
                StartRow(symbol: "switch.2", title: "Control Center",
                         text: "Open Control Center, tap +, Add a Control, choose Record")
                StartRow(symbol: "button.programmable", title: "Action button",
                         text: "Settings ▸ Action Button ▸ Controls ▸ Record")
                StartRow(symbol: "mic.badge.plus", title: "Siri",
                         text: "Ask Siri to start a meeting in \(Bundle.main.displayName)")
                SiriTipView(intent: StartRecordingIntent())
            }
        }
    }

    @ViewBuilder private var actions: some View {
        switch page {
        case .welcome:
            primary("Continue") { model.advance() }
        case .microphone:
            switch model.micStatus {
            case .undetermined:
                primary("Allow microphone") { Task { await model.requestMicrophone() } }
            case .granted:
                primary("Continue") { model.advance() }
            case .denied:
                primary("Open Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }
                Button("Continue") { model.advance() }
                    .buttonStyle(.glass)
                    .accessibilityLabel("Continue without the microphone")
            }
        case .oneDrive:
            EmptyView()
        case .startAnywhere:
            primary("Done") { model.complete() }
        }
    }

    private func primary(_ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.recapHeadline)
                .frame(maxWidth: .infinity, minHeight: Metric.minTapTarget)
        }
        .recapGlassButton(prominent: true)
        .accessibilityIdentifier(AccessibilityID.continueButton)
        .accessibilityLabel(label)
    }
}

private struct StartRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: Space.m) {
            Image(systemName: symbol)
                .font(.title3)
                .foregroundStyle(RecapColor.accent)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Space.xxs) {
                Text(title).font(.recapHeadline)
                Text(text).font(.recapBody).foregroundStyle(RecapColor.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Owns the model for the cover `RecapApp` presents.
struct OnboardingHost: View {
    @State private var model: OnboardingModel

    /// `folderChosen`: whether a OneDrive folder is saved and not lost when the person finishes (for the event).
    init(folderChosen: @escaping () -> Bool = { false }) {
        _model = State(initialValue: OnboardingModel(
            pages: OnboardingModel.pages(inserting: .oneDrive, beforeLast: OnboardingModel.defaultPages),
            folderChosen: folderChosen))
    }

    var body: some View {
        OnboardingView(model: model)
            .onAppear { model.refreshMicrophone() }
    }
}
