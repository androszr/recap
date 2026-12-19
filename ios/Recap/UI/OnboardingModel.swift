import Foundation
import Observation

/// One welcome page. The raw order of the cases is not the order shown; `OnboardingModel.defaultPages` is.
enum OnboardingPage: String, CaseIterable {
    case welcome, microphone, startAnywhere, oneDrive
}

/// The logic behind the first-run pages: which pages, where you are, the microphone answer and the shown-once flag.
@Observable
final class OnboardingModel {
    static let completedKey = "onboarding.completed"
    static let defaultPages: [OnboardingPage] = [.welcome, .microphone, .startAnywhere]

    /// `base` with `page` placed just before its last page, so a later step can slot a page in ahead of the last one.
    static func pages(inserting page: OnboardingPage, beforeLast base: [OnboardingPage]) -> [OnboardingPage] {
        guard !base.isEmpty else { return [page] }
        var result = base
        result.insert(page, at: base.count - 1)
        return result
    }

    /// `true` when nothing is remembered: a fresh install shows the pages.
    static func shouldShow(_ defaults: UserDefaults) -> Bool {
        !defaults.bool(forKey: completedKey)
    }

    /// Whether the welcome cover is up. Never over a recording: a first-run start from Control Center or a link
    /// must leave the recording screen and its Stop button in view; the welcome waits until the recording ends.
    static func shouldPresent(completed: Bool, recording: Bool) -> Bool {
        !completed && !recording
    }

    let pages: [OnboardingPage]
    private(set) var index = 0
    private(set) var micStatus: MicPermission
    /// Flips when the person finishes, to drive the success haptic.
    private(set) var completed = false

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let permission: MicrophonePermissionProviding
    @ObservationIgnored private let track: (String, [String: any Sendable]) -> Void
    @ObservationIgnored private let folderChosen: () -> Bool

    init(
        pages: [OnboardingPage] = OnboardingModel.defaultPages,
        defaults: UserDefaults = .standard,
        permission: MicrophonePermissionProviding = SystemMicrophonePermission(),
        track: @escaping (String, [String: any Sendable]) -> Void = { Analytics.track($0, $1) },
        folderChosen: @escaping () -> Bool = { false }
    ) {
        self.folderChosen = folderChosen
        self.pages = pages.isEmpty ? Self.defaultPages : pages
        self.defaults = defaults
        self.permission = permission
        self.track = track
        self.micStatus = permission.status
    }

    var current: OnboardingPage { pages[min(max(index, 0), pages.count - 1)] }
    var isLast: Bool { index >= pages.count - 1 }

    func advance() { index = min(index + 1, pages.count - 1) }
    func back() { index = max(index - 1, 0) }

    /// Called by the pager when the person swipes.
    func select(_ newIndex: Int) { index = min(max(newIndex, 0), pages.count - 1) }

    func refreshMicrophone() { micStatus = permission.status }

    /// Asks only when the answer is still open, then moves on whatever it was.
    func requestMicrophone() async {
        if permission.status == .undetermined {
            _ = await permission.request()
        }
        micStatus = permission.status
        advance()
    }

    func complete() {
        micStatus = permission.status
        defaults.set(true, forKey: Self.completedKey)
        completed = true
        track("onboarding_completed", ["mic_granted": micStatus == .granted, "folder_chosen": folderChosen()])
    }
}
