import Foundation

/// Small flags the app and its extensions share through the App Group.
/// A missing key reads as "not recording".
nonisolated struct SharedState: @unchecked Sendable {
    static let activeKey = "recording.active"
    static let startedAtKey = "recording.startedAt"

    private let defaults: UserDefaults

    init(defaults: UserDefaults) {
        self.defaults = defaults
    }

    /// The App Group's defaults, named by the `AppGroupID` Info key; the app's own defaults when the group is unavailable.
    init(bundle: Bundle = .main) {
        let group = (bundle.object(forInfoDictionaryKey: "AppGroupID") as? String) ?? ""
        self.defaults = (group.isEmpty ? nil : UserDefaults(suiteName: group)) ?? .standard
    }

    /// Longest a flag can honestly be true: a Live Activity lives at most 8 h active plus 4 h on the
    /// Lock Screen, and "no Live Activity, no recording". An older flag is a leftover from a killed process.
    static let staleAfter: TimeInterval = 12 * 60 * 60

    /// What the Control Center toggle reads: a recording is running (recording, paused or waiting
    /// after a call), the flag is not older than `staleAfter`, and a small clock step back is tolerated.
    func isRecording(now: Date) -> Bool {
        guard active, let startedAt else { return false }
        let age = now.timeIntervalSince(startedAt)
        return age >= -300 && age < Self.staleAfter
    }

    var active: Bool {
        get { (defaults.object(forKey: Self.activeKey) as? Bool) ?? false }
        nonmutating set { defaults.set(newValue, forKey: Self.activeKey) }
    }

    var startedAt: Date? {
        get { defaults.object(forKey: Self.startedAtKey) as? Date }
        nonmutating set {
            if let newValue { defaults.set(newValue, forKey: Self.startedAtKey) } else { defaults.removeObject(forKey: Self.startedAtKey) }
        }
    }
}
