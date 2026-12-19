import Foundation
import Testing
@testable import Recap

enum MeetingFixture {
    static let folder: URL = URL(filePath: #filePath)
        .deletingLastPathComponent()
        .appending(path: "Fixtures/meeting-v1", directoryHint: .isDirectory)

    static func data(_ name: String) throws -> Data {
        try Data(contentsOf: folder.appending(path: name))
    }

    static func metaObject() throws -> [String: Any] {
        try #require(JSONSerialization.jsonObject(with: data("meta.json")) as? [String: Any])
    }

    static func decodeMeta(_ object: [String: Any]) throws -> MeetingMeta {
        try JSONDecoder().decode(MeetingMeta.self, from: JSONSerialization.data(withJSONObject: object))
    }

    static func utc(_ string: String) -> Date {
        ISO8601DateFormatter().date(from: string)!
    }
}

struct MeetingMetaTests {
    @Test func fixtureDecodesEveryField() throws {
        let meta = try MeetingFixture.decodeMeta(MeetingFixture.metaObject())
        #expect(meta.schema == 1)
        #expect(meta.id == UUID(uuidString: "ABCDEF12-3456-7890-ABCD-EF1234567890"))
        #expect(meta.title == "Weekly sync")
        #expect(meta.startedAt == MeetingFixture.utc("2026-12-19T09:05:03Z"))
        #expect(meta.endedAt == MeetingFixture.utc("2026-12-19T09:05:05Z"))
        #expect(meta.durationS == 2.0)
        #expect(meta.gaps == [MeetingGap(startS: 1.0, endS: 1.5, reason: .interruption)])
        #expect(meta.recovered)
        #expect(meta.languageHint == .mixed)
        #expect(meta.audio == AudioInfo(codec: "aac", sampleRate: 48000, channels: 1, bitrate: 64000))
        #expect(meta.appVersion == "1.0")
        #expect(meta.appBuild == "42")
        #expect(meta.device == "iPhone17,1")
        #expect(meta.timeZone.secondsFromGMT() == 3600)
        #expect(!meta.isReadOnly)
    }

    @Test(arguments: [
        "title", "started_at", "ended_at", "duration_s", "gaps", "recovered",
        "language_hint", "audio", "app_version", "app_build", "device",
    ])
    func missingOptionalKeyGetsItsDefault(key: String) throws {
        var object = try MeetingFixture.metaObject()
        object.removeValue(forKey: key)
        let meta = try MeetingFixture.decodeMeta(object)
        switch key {
        case "title": #expect(meta.title.hasPrefix("Meeting ") && meta.title.contains(":05"))
        case "started_at": #expect(meta.startedAt == Date(timeIntervalSince1970: 0))
        case "ended_at": #expect(meta.endedAt == meta.startedAt.addingTimeInterval(2))
        case "duration_s": #expect(meta.durationS == 0)
        case "gaps": #expect(meta.gaps.isEmpty)
        case "recovered": #expect(!meta.recovered)
        case "language_hint": #expect(meta.languageHint == .pl)
        case "audio": #expect(meta.audio == AudioInfo(codec: "aac", sampleRate: 48000, channels: 1, bitrate: 64000))
        case "app_version": #expect(meta.appVersion == "")
        case "app_build": #expect(meta.appBuild == "")
        default: #expect(meta.device == "")
        }
    }

    @Test func titleDefaultKeepsTwoDigitMinutes() throws {
        var object = try MeetingFixture.metaObject()
        object.removeValue(forKey: "title")
        object["started_at"] = "2026-12-19T10:05:03+01:00"
        let meta = try MeetingFixture.decodeMeta(object)
        #expect(meta.title.contains(":05"))
    }

    @Test(arguments: [#""de""#, "42", #""""#])
    func unknownLanguageHintFallsBackToPolish(literal: String) throws {
        var object = try MeetingFixture.metaObject()
        object["language_hint"] = try JSONSerialization.jsonObject(with: Data(literal.utf8), options: .fragmentsAllowed)
        #expect(try MeetingFixture.decodeMeta(object).languageHint == .pl)
    }

    @Test func partialAudioKeysDefaultOnTheirOwn() throws {
        var object = try MeetingFixture.metaObject()
        object["audio"] = ["bitrate": 32000]
        let meta = try MeetingFixture.decodeMeta(object)
        #expect(meta.audio == AudioInfo(codec: "aac", sampleRate: 48000, channels: 1, bitrate: 32000))
    }

    @Test func unknownKeysSurviveARoundTrip() throws {
        let meta = try MeetingFixture.decodeMeta(MeetingFixture.metaObject())
        let again = try JSONDecoder().decode(MeetingMeta.self, from: JSONEncoder().encode(meta))
        #expect(again == meta)
        #expect(again.extras["x_future"] == .object(["kept": .bool(true)]))
    }

    @Test func unknownGapReasonSurvivesARoundTrip() throws {
        var object = try MeetingFixture.metaObject()
        object["gaps"] = [["start_s": 1.0, "end_s": 2.0, "reason": "alien_signal"]]
        let meta = try MeetingFixture.decodeMeta(object)
        let again = try JSONDecoder().decode(MeetingMeta.self, from: JSONEncoder().encode(meta))
        #expect(again.gaps.first?.reason.rawValue == "alien_signal")
    }

    @Test func newerSchemaIsReadOnly() throws {
        var object = try MeetingFixture.metaObject()
        object["schema"] = 2
        #expect(try MeetingFixture.decodeMeta(object).isReadOnly)
    }

    @Test func missingIDThrows() throws {
        var object = try MeetingFixture.metaObject()
        object.removeValue(forKey: "id")
        #expect(throws: MeetingMeta.Error.missingID) { try MeetingFixture.decodeMeta(object) }
    }

    @Test func fractionalSecondTimestampsDecode() throws {
        var object = try MeetingFixture.metaObject()
        object["started_at"] = "2026-12-19T09:05:03.500Z"
        let meta = try MeetingFixture.decodeMeta(object)
        #expect(meta.startedAt == MeetingFixture.utc("2026-12-19T09:05:03Z").addingTimeInterval(0.5))
    }

    @Test func languageDefaultReadsUserDefaults() throws {
        let suite = UserDefaults(suiteName: UUID().uuidString)!
        #expect(LanguageHint.storedDefault(in: suite) == .pl)
        suite.set("klingon", forKey: LanguageHint.defaultsKey)
        #expect(LanguageHint.storedDefault(in: suite) == .pl)
        suite.set("en", forKey: LanguageHint.defaultsKey)
        #expect(LanguageHint.storedDefault(in: suite) == .en)
    }
}
