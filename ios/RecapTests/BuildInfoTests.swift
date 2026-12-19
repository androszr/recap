import Foundation
import Testing
@testable import Recap

struct BuildInfoTests {
    @Test func readsVersionAndBuildFromTheInfoDictionary() {
        let info = BuildInfo.from(["CFBundleShortVersionString": "1.0", "CFBundleVersion": "42"])
        #expect(info.version == "1.0")
        #expect(info.build == 42)
    }

    @Test func missingKeysFallBackToDefaults() {
        let info = BuildInfo.from([:])
        #expect(info.version == "0")
        #expect(info.build == 0)
    }

    @Test func aNonNumericBuildIsZero() {
        let info = BuildInfo.from(["CFBundleShortVersionString": "1.0", "CFBundleVersion": "abc"])
        #expect(info.version == "1.0")
        #expect(info.build == 0)
    }
}
