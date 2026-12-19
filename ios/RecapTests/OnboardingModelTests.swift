import Foundation
import Testing
@testable import Recap

@MainActor
private final class FakeMicrophone: MicrophonePermissionProviding {
    var status: MicPermission
    var grantsWhenAsked: Bool
    private(set) var requestCount = 0

    init(_ status: MicPermission, grantsWhenAsked: Bool = true) {
        self.status = status
        self.grantsWhenAsked = grantsWhenAsked
    }

    func request() async -> Bool {
        requestCount += 1
        status = grantsWhenAsked ? .granted : .denied
        return grantsWhenAsked
    }
}

@MainActor
private final class Sent {
    var events: [(name: String, micGranted: Bool?)] = []
}

@MainActor
struct OnboardingModelTests {
    private func suite() -> (UserDefaults, () -> Void) {
        let name = "onboarding-tests-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        return (defaults, { defaults.removePersistentDomain(forName: name) })
    }

    private func model(_ mic: FakeMicrophone, defaults: UserDefaults, sent: Sent = Sent(), pages: [OnboardingPage] = OnboardingModel.defaultPages) -> OnboardingModel {
        OnboardingModel(pages: pages, defaults: defaults, permission: mic, track: { name, properties in
            sent.events.append((name, properties["mic_granted"] as? Bool))
        })
    }

    @Test func defaultPagesAreInOrder() {
        #expect(OnboardingModel.defaultPages == [.welcome, .microphone, .startAnywhere])
    }

    @Test func insertingPutsThePageBeforeTheLast() {
        let base: [OnboardingPage] = [.welcome, .startAnywhere]
        let result = OnboardingModel.pages(inserting: .microphone, beforeLast: base)
        #expect(result == [.welcome, .microphone, .startAnywhere])
        #expect(result.count - 2 == result.firstIndex(of: .microphone))
        #expect(result.last == .startAnywhere)
        let three = OnboardingModel.pages(inserting: .welcome, beforeLast: OnboardingModel.defaultPages)
        #expect(three == [.welcome, .microphone, .welcome, .startAnywhere])
    }

    @Test func shouldShowUntilCompleted() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        #expect(OnboardingModel.shouldShow(defaults))
        model(FakeMicrophone(.granted), defaults: defaults).complete()
        #expect(OnboardingModel.shouldShow(defaults) == false)
    }

    @Test func coverNeverHidesARecording() {
        #expect(OnboardingModel.shouldPresent(completed: false, recording: false))
        #expect(OnboardingModel.shouldPresent(completed: false, recording: true) == false)
        #expect(OnboardingModel.shouldPresent(completed: true, recording: false) == false)
        #expect(OnboardingModel.shouldPresent(completed: true, recording: true) == false)
    }

    @Test func advanceAndBackClamp() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        let model = model(FakeMicrophone(.granted), defaults: defaults)
        model.back()
        #expect(model.index == 0)
        #expect(model.isLast == false)
        for _ in 0..<10 { model.advance() }
        #expect(model.index == model.pages.count - 1)
        #expect(model.isLast)
        #expect(model.current == .startAnywhere)
    }

    @Test func asksOnceWhenUndetermined() async {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        let mic = FakeMicrophone(.undetermined)
        let model = model(mic, defaults: defaults)
        await model.requestMicrophone()
        #expect(mic.requestCount == 1)
        #expect(model.micStatus == .granted)
        #expect(model.index == 1)
    }

    @Test func neverAsksWhenGrantedOrDenied() async {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        for status in [MicPermission.granted, .denied] {
            let mic = FakeMicrophone(status)
            let model = model(mic, defaults: defaults)
            await model.requestMicrophone()
            #expect(mic.requestCount == 0)
            #expect(model.index == 1, "a denied microphone still moves on")
        }
    }

    @Test func completeSendsOneEventWithTheMicrophoneAnswer() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        for (status, expected) in [(MicPermission.granted, true), (.denied, false)] {
            let sent = Sent()
            model(FakeMicrophone(status), defaults: defaults, sent: sent).complete()
            #expect(sent.events.count == 1)
            #expect(sent.events.first?.name == "onboarding_completed")
            #expect(sent.events.first?.micGranted == expected)
        }
    }

    @Test func completeRemembersWithoutTouchingStandardDefaults() {
        let (defaults, cleanup) = suite()
        defer { cleanup() }
        model(FakeMicrophone(.granted), defaults: defaults).complete()
        #expect(defaults.bool(forKey: "onboarding.completed"))
    }
}
