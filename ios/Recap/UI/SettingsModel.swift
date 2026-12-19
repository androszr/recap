import Foundation
import Observation

/// The logic behind Settings: default language, the usage-counts switch, version text and the replay of the welcome.
@Observable
final class SettingsModel {
    private(set) var languageHint: LanguageHint
    private(set) var shareUsageCounts: Bool

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let info: [String: Any]
    @ObservationIgnored private let onLanguageChange: ((LanguageHint) -> Void)?

    init(
        defaults: UserDefaults = .standard,
        info: [String: Any] = Bundle.main.infoDictionary ?? [:],
        onLanguageChange: ((LanguageHint) -> Void)? = nil
    ) {
        self.defaults = defaults
        self.info = info
        self.onLanguageChange = onLanguageChange
        self.languageHint = LanguageHint.storedDefault(in: defaults)
        // A missing key means counts are on.
        self.shareUsageCounts = !((defaults.object(forKey: AnalyticsClient.optOutKey) as? Bool) ?? false)
    }

    func setLanguageHint(_ hint: LanguageHint) {
        languageHint = hint
        defaults.set(hint.rawValue, forKey: LanguageHint.defaultsKey)
        onLanguageChange?(hint)
    }

    /// Takes effect at once: the analytics wrapper reads the key on every call. Sends nothing itself.
    func setShareUsageCounts(_ share: Bool) {
        shareUsageCounts = share
        defaults.set(!share, forKey: AnalyticsClient.optOutKey)
    }

    var versionText: String {
        let short = (info["CFBundleShortVersionString"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "—"
        let build = (info["CFBundleVersion"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? "—"
        return "Version \(short) (\(build))"
    }

    var showsDiagnostics: Bool {
        #if DEBUG
        true
        #else
        false
        #endif
    }

    /// True between the tap on "Show first-run again" and the sheet finishing its dismissal.
    private(set) var replayPending = false

    /// Remembers the request; the flag flips only once the sheet is gone (`commitPendingReplay`).
    func requestReplay() { replayPending = true }

    func commitPendingReplay() {
        guard replayPending else { return }
        replayPending = false
        showFirstRunAgain()
    }

    func showFirstRunAgain() {
        defaults.set(false, forKey: OnboardingModel.completedKey)
    }
}
