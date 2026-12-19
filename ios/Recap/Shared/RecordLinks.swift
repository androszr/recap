import Foundation

/// The app's own record link, built in one place so the scheme is never written in Swift.
nonisolated enum RecordLinks {
    /// `<scheme>://record`, with `?from=` only for the two sources the router reads back.
    static func recordURL(scheme: String, from source: RecordingSource?) -> URL {
        var components = URLComponents()
        components.scheme = scheme
        components.host = "record"
        switch source {
        case .widget, .liveActivity:
            components.queryItems = [URLQueryItem(name: "from", value: source?.rawValue)]
        default:
            break
        }
        return components.url ?? URL(fileURLWithPath: "/")
    }

    /// The `URLScheme` Info key, then the first `CFBundleURLTypes` scheme; `""` when neither exists.
    static var scheme: String {
        scheme(in: .main)
    }

    static func scheme(in bundle: Bundle) -> String {
        if let key = bundle.object(forInfoDictionaryKey: "URLScheme") as? String, !key.isEmpty, !key.hasPrefix("$(") {
            return key
        }
        let types = bundle.object(forInfoDictionaryKey: "CFBundleURLTypes") as? [[String: Any]]
        return (types?.first?["CFBundleURLSchemes"] as? [String])?.first ?? ""
    }

    /// The link for the running bundle, `nil` when no scheme is configured (the widget then sets no URL).
    static func recordURL(from source: RecordingSource?) -> URL? {
        let scheme = scheme
        return scheme.isEmpty ? nil : recordURL(scheme: scheme, from: source)
    }
}
