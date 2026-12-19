import Foundation

/// Which build is running: the marketing version and the build number from the
/// built Info.plist. The build number is the CI run number on a TestFlight build.
struct BuildInfo: Equatable {
    let version: String
    let build: Int

    /// Missing or non-numeric values fall back to `"0"` and `0`.
    static func from(_ info: [String: Any]) -> BuildInfo {
        let version = (info["CFBundleShortVersionString"] as? String) ?? "0"
        let build = (info["CFBundleVersion"] as? String).flatMap { Int($0) } ?? 0
        return BuildInfo(version: version, build: build)
    }

    static let current = BuildInfo.from(Bundle.main.infoDictionary ?? [:])
}
