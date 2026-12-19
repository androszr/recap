import Foundation
import PostHog

/// The one analytics wrapper. Everything the app measures goes through
/// `Analytics.track`; this is the only file that imports the SDK.
/// Never sends names, titles or anything personal.

protocol AnalyticsSink {
    func setUp(key: String, host: URL, superProperties: [String: any Sendable], distinctID: String)
    func capture(_ event: String, _ properties: [String: any Sendable])
}

struct AnalyticsEnvironment {
    var key: String
    var host: URL
    var isTesting: Bool
    var defaults: UserDefaults
    var appVersion: String
    var isDebugBuild: Bool

    static var live: AnalyticsEnvironment {
        let hostString = Bundle.main.infoString("PostHogHost")
        let host = URL(string: "https://" + hostString) ?? URL(string: "https://eu.i.posthog.com")!
        #if DEBUG
        let isDebug = true
        #else
        let isDebug = false
        #endif
        return AnalyticsEnvironment(
            key: Bundle.main.infoString("PostHogProjectKey"),
            host: host,
            isTesting: ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil,
            defaults: .standard,
            appVersion: Bundle.main.infoString("CFBundleShortVersionString"),
            isDebugBuild: isDebug
        )
    }
}

final class AnalyticsClient {
    static let optOutKey = "analytics.optOut"
    static let anonymousIDKey = "analytics.anonymousID"
    /// String property values longer than this are dropped, never truncated.
    static let maxStringLength = 64

    private let environment: AnalyticsEnvironment
    private let sink: AnalyticsSink

    /// Enabled only with a key, outside tests, and without an opt-out (a missing opt-out key means `false`).
    var isEnabled: Bool {
        let optOut = (environment.defaults.object(forKey: Self.optOutKey) as? Bool) ?? false
        return !environment.key.isEmpty && !environment.isTesting && !optOut
    }

    init(environment: AnalyticsEnvironment, sink: AnalyticsSink) {
        self.environment = environment
        self.sink = sink
        ensureSetUp()
    }

    private var isSetUp = false

    /// Sets the sink up once, the first time the client is enabled: at launch, or later when counts are switched back on.
    private func ensureSetUp() {
        guard !isSetUp, isEnabled else { return }
        isSetUp = true
        let distinctID = Self.anonymousID(in: environment.defaults)
        sink.setUp(
            key: environment.key,
            host: environment.host,
            superProperties: [
                "app": "recap",
                "app_version": environment.appVersion,
                "platform": "ios",
                "build": environment.isDebugBuild ? "debug" : "release",
            ],
            distinctID: distinctID
        )
    }

    func track(_ event: String, _ properties: [String: any Sendable] = [:]) {
        guard isEnabled else { return }
        ensureSetUp()
        sink.capture(event, properties.filter { _, value in
            if let text = value as? String { return text.count <= Self.maxStringLength }
            return true
        })
    }

    private static func anonymousID(in defaults: UserDefaults) -> String {
        if let stored = defaults.string(forKey: anonymousIDKey), !stored.isEmpty { return stored }
        let fresh = UUID().uuidString
        defaults.set(fresh, forKey: anonymousIDKey)
        return fresh
    }
}

enum Analytics {
    private static var client: AnalyticsClient?

    static func configure() {
        client = AnalyticsClient(environment: .live, sink: PostHogSink())
    }

    static func track(_ event: String, _ properties: [String: any Sendable] = [:]) {
        client?.track(event, properties)
    }
}

final class PostHogSink: AnalyticsSink {
    private var distinctID = ""

    func setUp(key: String, host: URL, superProperties: [String: any Sendable], distinctID: String) {
        self.distinctID = distinctID
        let config = PostHogConfig(projectToken: key, host: host.absoluteString)
        config.captureApplicationLifecycleEvents = false
        config.captureScreenViews = false
        config.captureElementInteractions = false
        config.captureSwiftUIElementInteractions = false
        config.sessionReplay = false
        config.enableSwizzling = false
        config.surveys = false
        config.rageClickConfig.enabled = false
        config.capturePushNotificationSubscriptions = false
        config.capturePushNotificationOpened = false
        config.preloadFeatureFlags = false
        PostHogSDK.shared.setup(config)
        PostHogSDK.shared.register(superProperties)
    }

    func capture(_ event: String, _ properties: [String: any Sendable]) {
        PostHogSDK.shared.capture(event, distinctId: distinctID, properties: properties)
    }
}
