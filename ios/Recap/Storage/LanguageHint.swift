import Foundation

/// The language a meeting is mostly spoken in. Stored only; nothing on the phone acts on it.
nonisolated enum LanguageHint: String, Codable, CaseIterable, Sendable {
    case pl, en, mixed

    static let defaultsKey = "recording.defaultLanguageHint"

    /// Anything unrecognised, empty or not a string decodes as Polish.
    init(from decoder: Decoder) throws {
        let raw = try? decoder.singleValueContainer().decode(String.self)
        self = raw.flatMap(LanguageHint.init(rawValue:)) ?? .pl
    }

    static func storedDefault(in defaults: UserDefaults = .standard) -> LanguageHint {
        defaults.string(forKey: defaultsKey).flatMap(LanguageHint.init(rawValue:)) ?? .pl
    }
}
