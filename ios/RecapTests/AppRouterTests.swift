import Foundation
import Testing
@testable import Recap

struct AppRouterTests {
    private func route(_ string: String) -> AppRoute {
        AppRouter.route(URL(string: string)!, scheme: "minutes")
    }

    private let id = UUID()

    @Test func recordLinkStartsRecording() {
        #expect(route("minutes://record") == .record)
    }

    @Test func schemeIsCaseInsensitive() {
        #expect(route("MINUTES://record") == .record)
    }

    @Test func meetingLinkCarriesTheID() {
        #expect(route("minutes://meeting/\(id.uuidString)") == .meeting(id))
    }

    @Test func uppercaseAndLowercaseUUIDsAreAccepted() {
        #expect(route("minutes://meeting/\(id.uuidString.uppercased())") == .meeting(id))
        #expect(route("minutes://meeting/\(id.uuidString.lowercased())") == .meeting(id))
    }

    @Test func badUUIDIsIgnored() {
        #expect(route("minutes://meeting/not-a-uuid") == .ignored)
    }

    @Test func meetingWithoutIDIsIgnored() {
        #expect(route("minutes://meeting") == .ignored)
    }

    @Test func extraPathComponentIsIgnored() {
        #expect(route("minutes://record/extra") == .ignored)
        #expect(route("minutes://meeting/\(id.uuidString)/more") == .ignored)
    }

    @Test func queryIsIgnored() {
        #expect(route("minutes://record?x=1") == .ignored)
    }

    @Test func unknownHostIsIgnored() {
        #expect(route("minutes://settings") == .ignored)
    }

    @Test func otherSchemesAreIgnored() {
        #expect(route("https://record") == .ignored)
        #expect(route("other://record") == .ignored)
    }

    @Test func bundleSchemeReachedTheBuiltPlist() {
        #expect(AppRouter.bundleScheme == "minutes")
    }
}
