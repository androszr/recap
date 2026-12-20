import Foundation
import Testing
@testable import Recap

struct AppRouterTests {
    private func route(_ string: String) -> AppRoute {
        AppRouter.route(URL(string: string)!, scheme: "bobrecap")
    }

    private let id = UUID()

    @Test func recordLinkIsRecognised() {
        #expect(route("bobrecap://record") == .record)
    }

    @Test func schemeIsCaseInsensitive() {
        #expect(route("BOBRECAP://record") == .record)
    }

    @Test func meetingLinkCarriesTheID() {
        #expect(route("bobrecap://meeting/\(id.uuidString)") == .meeting(id))
    }

    @Test func uppercaseAndLowercaseUUIDsAreAccepted() {
        #expect(route("bobrecap://meeting/\(id.uuidString.uppercased())") == .meeting(id))
        #expect(route("bobrecap://meeting/\(id.uuidString.lowercased())") == .meeting(id))
    }

    @Test func badUUIDIsIgnored() {
        #expect(route("bobrecap://meeting/not-a-uuid") == .ignored)
    }

    @Test func meetingWithoutIDIsIgnored() {
        #expect(route("bobrecap://meeting") == .ignored)
    }

    @Test func extraPathComponentIsIgnored() {
        #expect(route("bobrecap://record/extra") == .ignored)
        #expect(route("bobrecap://meeting/\(id.uuidString)/more") == .ignored)
    }

    @Test func queryIsIgnored() {
        #expect(route("bobrecap://record?x=1") == .ignored)
        #expect(route("bobrecap://record?from=widget") == .ignored)
        #expect(route("bobrecap://record?from=live_activity") == .ignored)
    }

    @Test func oldSchemeIsIgnored() {
        #expect(route("minutes://record") == .ignored)
        #expect(route("minutes://meeting/\(id.uuidString)") == .ignored)
    }

    @Test func unknownHostIsIgnored() {
        #expect(route("bobrecap://settings") == .ignored)
    }

    @Test func otherSchemesAreIgnored() {
        #expect(route("https://record") == .ignored)
        #expect(route("other://record") == .ignored)
    }

    @Test func bundleSchemeReachedTheBuiltPlist() {
        #expect(AppRouter.bundleScheme == "bobrecap")
    }
}
