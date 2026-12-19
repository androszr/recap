import ActivityKit
import Foundation

/// The "Tap to start" Lock Screen card: what a start from outside the app leaves when the microphone
/// could not begin. It is a Live Activity phase, not a notification, so it needs no new permission.
enum TapToStartCard {
    static let meetingID = "tap-to-start"
    static let lifetime: TimeInterval = 5 * 60

    static func show() async {
        await end()
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let state = RecordingActivityAttributes.ContentState(needsTap: true)
        // A refused request has nowhere to surface; the failure is already counted by the caller.
        _ = try? Activity.request(
            attributes: RecordingActivityAttributes(meetingID: meetingID),
            content: ActivityContent(state: state, staleDate: Date().addingTimeInterval(lifetime)),
            pushType: nil
        )
    }

    static func end() async {
        for card in Activity<RecordingActivityAttributes>.activities where card.attributes.meetingID == meetingID {
            await card.end(nil, dismissalPolicy: .immediate)
        }
    }
}
