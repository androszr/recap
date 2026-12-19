import Foundation
import Observation

nonisolated enum AppRoute: Equatable, Sendable {
    case record
    case meeting(UUID)
    case ignored
}

enum AppRouter {
    /// The last link the app was opened with; later steps act on it.
    @Observable
    final class State {
        var lastRoute: AppRoute?
    }

    /// `<scheme>://record` and `<scheme>://meeting/<uuid>` only. Everything else is ignored.
    nonisolated static func route(_ url: URL, scheme: String) -> AppRoute {
        guard let urlScheme = url.scheme, urlScheme.caseInsensitiveCompare(scheme) == .orderedSame,
              !scheme.isEmpty,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              components.fragment == nil,
              let host = components.host?.lowercased()
        else { return .ignored }

        let path = components.path
        switch host {
        case "record":
            // Only the one `from=` item the app's own links carry; any other query is ignored.
            let items = components.queryItems ?? []
            guard path.isEmpty, items.isEmpty || (items.count == 1 && items[0].name == "from") else { return .ignored }
            return .record
        case "meeting":
            guard components.query == nil else { return .ignored }
            let parts = path.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
            // A leading slash yields ["", "<uuid>"]; anything longer has an extra component.
            guard parts.count == 2, parts[0].isEmpty, let id = UUID(uuidString: parts[1]) else { return .ignored }
            return .meeting(id)
        default:
            return .ignored
        }
    }

    /// Where a record link came from: `?from=widget` and `?from=live_activity` only; anything else is a plain link.
    nonisolated static func source(for url: URL) -> RecordingSource {
        let from = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "from" }?.value
        switch from {
        case RecordingSource.widget.rawValue: return .widget
        case RecordingSource.liveActivity.rawValue: return .liveActivity
        default: return .deepLink
        }
    }

    /// The first `CFBundleURLSchemes` entry of the running bundle, `""` when missing.
    static var bundleScheme: String {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        let schemes = types?.first?["CFBundleURLSchemes"] as? [String]
        return schemes?.first ?? ""
    }
}
