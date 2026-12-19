import Foundation

/// A small JSON value, so keys this version does not know survive a decode and re-encode.
nonisolated enum JSONValue: Codable, Equatable, Sendable {
    case null
    case bool(Bool)
    case number(TimeInterval)
    case string(String)
    case array([JSONValue])
    case object([String: JSONValue])

    init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        if container.decodeNil() {
            self = .null
        } else if let value = try? container.decode(Bool.self) {
            self = .bool(value)
        } else if let value = try? container.decode(Double.self) {
            self = .number(value)
        } else if let value = try? container.decode(String.self) {
            self = .string(value)
        } else if let value = try? container.decode([JSONValue].self) {
            self = .array(value)
        } else {
            self = .object(try container.decode([String: JSONValue].self))
        }
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        switch self {
        case .null: try container.encodeNil()
        case .bool(let value): try container.encode(value)
        case .number(let value): try container.encode(value)
        case .string(let value): try container.encode(value)
        case .array(let value): try container.encode(value)
        case .object(let value): try container.encode(value)
        }
    }
}

/// Why a stretch of the meeting has no sound. String-backed so an unknown reason round-trips.
nonisolated struct GapReason: RawRepresentable, Codable, Equatable, Hashable, Sendable {
    let rawValue: String
    init(rawValue: String) { self.rawValue = rawValue }

    static let interruption = GapReason(rawValue: "interruption")
    static let routeChange = GapReason(rawValue: "route_change")
    static let crash = GapReason(rawValue: "crash")

    init(from decoder: Decoder) throws {
        rawValue = (try? decoder.singleValueContainer().decode(String.self)) ?? ""
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

nonisolated struct MeetingGap: Codable, Equatable, Sendable {
    var startS: TimeInterval
    var endS: TimeInterval
    var reason: GapReason

    init(startS: TimeInterval, endS: TimeInterval, reason: GapReason) {
        self.startS = startS
        self.endS = endS
        self.reason = reason
    }

    private enum Keys: String, CodingKey { case startS = "start_s", endS = "end_s", reason }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        startS = try c.decodeIfPresent(Double.self, forKey: .startS) ?? 0
        endS = try c.decodeIfPresent(Double.self, forKey: .endS) ?? 0
        reason = try c.decodeIfPresent(GapReason.self, forKey: .reason) ?? .interruption
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(startS, forKey: .startS)
        try c.encode(endS, forKey: .endS)
        try c.encode(reason, forKey: .reason)
    }
}

nonisolated struct AudioInfo: Codable, Equatable, Sendable {
    var codec: String = "aac"
    var sampleRate: Int = 48000
    var channels: Int = 1
    var bitrate: Int = 64000

    init(codec: String = "aac", sampleRate: Int = 48000, channels: Int = 1, bitrate: Int = 64000) {
        self.codec = codec
        self.sampleRate = sampleRate
        self.channels = channels
        self.bitrate = bitrate
    }

    private enum Keys: String, CodingKey { case codec, sampleRate = "sample_rate", channels, bitrate }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: Keys.self)
        codec = try c.decodeIfPresent(String.self, forKey: .codec) ?? "aac"
        sampleRate = try c.decodeIfPresent(Int.self, forKey: .sampleRate) ?? 48000
        channels = try c.decodeIfPresent(Int.self, forKey: .channels) ?? 1
        bitrate = try c.decodeIfPresent(Int.self, forKey: .bitrate) ?? 64000
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: Keys.self)
        try c.encode(codec, forKey: .codec)
        try c.encode(sampleRate, forKey: .sampleRate)
        try c.encode(channels, forKey: .channels)
        try c.encode(bitrate, forKey: .bitrate)
    }
}

/// `meta.json`, schema 1. Every key but `id` has a default on read; keys this version does not know are kept.
nonisolated struct MeetingMeta: Codable, Equatable, Sendable {
    enum Error: Swift.Error, Equatable { case missingID }

    /// Pass the folder's own date in `JSONDecoder.userInfo` to stand in for a missing `started_at`.
    static let folderDateKey = CodingUserInfoKey(rawValue: "recap.meeting.folderDate")!

    var schema: Int = 1
    var id: UUID
    var title: String
    var startedAt: Date
    var endedAt: Date
    var durationS: TimeInterval
    var gaps: [MeetingGap]
    var recovered: Bool
    var languageHint: LanguageHint
    var audio: AudioInfo
    var appVersion: String
    var appBuild: String
    /// Hardware model identifier such as `iPhone17,1`, never the device name.
    var device: String
    /// Not persisted as such: taken from the decoded offset, or the current zone for a new meeting.
    var timeZone: TimeZone
    var extras: [String: JSONValue]

    var isReadOnly: Bool { schema > 1 }

    init(
        id: UUID,
        startedAt: Date,
        endedAt: Date? = nil,
        durationS: TimeInterval = 0,
        gaps: [MeetingGap] = [],
        recovered: Bool = false,
        languageHint: LanguageHint = .pl,
        audio: AudioInfo = AudioInfo(),
        appVersion: String = "",
        appBuild: String = "",
        device: String = "",
        timeZone: TimeZone = .current
    ) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt ?? startedAt.addingTimeInterval(durationS)
        self.durationS = durationS
        self.gaps = gaps
        self.recovered = recovered
        self.languageHint = languageHint
        self.audio = audio
        self.appVersion = appVersion
        self.appBuild = appBuild
        self.device = device
        self.timeZone = timeZone
        self.title = MeetingMeta.defaultTitle(startedAt: startedAt, timeZone: timeZone)
        self.extras = [:]
    }

    static func defaultTitle(startedAt: Date, timeZone: TimeZone) -> String {
        let style = Date.FormatStyle(timeZone: timeZone).hour().minute(.twoDigits)
        return "Meeting " + startedAt.formatted(style)
    }

    private struct AnyKey: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { nil }
        init(_ string: String) { stringValue = string }
    }

    private static let known: Set<String> = [
        "schema", "id", "title", "started_at", "ended_at", "duration_s", "gaps", "recovered",
        "language_hint", "audio", "app_version", "app_build", "device",
    ]

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: AnyKey.self)
        guard let idString = try? c.decodeIfPresent(String.self, forKey: AnyKey("id")),
              let id = UUID(uuidString: idString) else { throw Error.missingID }
        self.id = id
        schema = try c.decodeIfPresent(Int.self, forKey: AnyKey("schema")) ?? 1

        let startedString = try c.decodeIfPresent(String.self, forKey: AnyKey("started_at"))
        let parsedStart = startedString.flatMap(MeetingTimestamp.parse)
        let folderDate = decoder.userInfo[MeetingMeta.folderDateKey] as? Date
        startedAt = parsedStart?.date ?? folderDate ?? Date(timeIntervalSince1970: 0)
        timeZone = parsedStart?.timeZone ?? .current

        durationS = try c.decodeIfPresent(Double.self, forKey: AnyKey("duration_s")) ?? 0
        let endedString = try c.decodeIfPresent(String.self, forKey: AnyKey("ended_at"))
        endedAt = endedString.flatMap(MeetingTimestamp.parse)?.date ?? startedAt.addingTimeInterval(durationS)
        gaps = try c.decodeIfPresent([MeetingGap].self, forKey: AnyKey("gaps")) ?? []
        recovered = try c.decodeIfPresent(Bool.self, forKey: AnyKey("recovered")) ?? false
        languageHint = try c.decodeIfPresent(LanguageHint.self, forKey: AnyKey("language_hint")) ?? .pl
        audio = try c.decodeIfPresent(AudioInfo.self, forKey: AnyKey("audio")) ?? AudioInfo()
        appVersion = try c.decodeIfPresent(String.self, forKey: AnyKey("app_version")) ?? ""
        appBuild = try c.decodeIfPresent(String.self, forKey: AnyKey("app_build")) ?? ""
        device = try c.decodeIfPresent(String.self, forKey: AnyKey("device")) ?? ""
        title = try c.decodeIfPresent(String.self, forKey: AnyKey("title"))
            ?? MeetingMeta.defaultTitle(startedAt: startedAt, timeZone: timeZone)

        var extras: [String: JSONValue] = [:]
        for key in c.allKeys where !MeetingMeta.known.contains(key.stringValue) {
            extras[key.stringValue] = try c.decode(JSONValue.self, forKey: key)
        }
        self.extras = extras
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: AnyKey.self)
        try c.encode(schema, forKey: AnyKey("schema"))
        try c.encode(id.uuidString, forKey: AnyKey("id"))
        try c.encode(title, forKey: AnyKey("title"))
        try c.encode(MeetingTimestamp.format(startedAt, in: timeZone), forKey: AnyKey("started_at"))
        try c.encode(MeetingTimestamp.format(endedAt, in: timeZone), forKey: AnyKey("ended_at"))
        try c.encode(durationS, forKey: AnyKey("duration_s"))
        try c.encode(gaps, forKey: AnyKey("gaps"))
        try c.encode(recovered, forKey: AnyKey("recovered"))
        try c.encode(languageHint, forKey: AnyKey("language_hint"))
        try c.encode(audio, forKey: AnyKey("audio"))
        try c.encode(appVersion, forKey: AnyKey("app_version"))
        try c.encode(appBuild, forKey: AnyKey("app_build"))
        try c.encode(device, forKey: AnyKey("device"))
        for (key, value) in extras where !MeetingMeta.known.contains(key) {
            try c.encode(value, forKey: AnyKey(key))
        }
    }
}

/// ISO 8601 with the meeting's own UTC offset; decode accepts it with or without fractional seconds.
nonisolated enum MeetingTimestamp {
    static func format(_ date: Date, in timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSXXX"
        return formatter.string(from: date)
    }

    static func parse(_ string: String) -> (date: Date, timeZone: TimeZone)? {
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard let date = fractional.date(from: string) ?? plain.date(from: string) else { return nil }
        return (date, offset(of: string) ?? .gmt)
    }

    private static func offset(of string: String) -> TimeZone? {
        guard string.count >= 6 else { return nil }
        let tail = Array(string.suffix(6))
        guard tail[0] == "+" || tail[0] == "-", tail[3] == ":",
              let hours = Int(String(tail[1...2])), let minutes = Int(String(tail[4...5])) else { return nil }
        let seconds = (hours * 3600 + minutes * 60) * (tail[0] == "-" ? -1 : 1)
        return TimeZone(secondsFromGMT: seconds)
    }
}
