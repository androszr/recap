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
    /// `record` opens the app; it never starts a recording.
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
            guard path.isEmpty, components.query == nil else { return .ignored }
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

    /// The first `CFBundleURLSchemes` entry of the running bundle, `""` when missing.
    static var bundleScheme: String {
        let types = Bundle.main.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        let schemes = types?.first?["CFBundleURLSchemes"] as? [String]
        return schemes?.first ?? ""
    }
}
