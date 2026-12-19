import ActivityKit
import Foundation

/// The Live Activity seam; tests use a fake and never touch ActivityKit.
protocol LiveActivityControlling: AnyObject {
    func start(meetingID: String, state: RecordingActivityAttributes.ContentState) throws
    func update(_ state: RecordingActivityAttributes.ContentState) async
    func end() async
    /// Ends every card left by a process that is gone, except the one for `meetingID`.
    func endOrphans(except meetingID: String?) async
}

enum LiveActivityError: Error { case unavailable }

/// ActivityKit calls are not main-actor bound; this class is used from the main actor only, one call at a time.
final class ActivityKitController: LiveActivityControlling, @unchecked Sendable {
    nonisolated(unsafe) private var activity: Activity<RecordingActivityAttributes>?

    nonisolated func start(meetingID: String, state: RecordingActivityAttributes.ContentState) throws {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { throw LiveActivityError.unavailable }
        do {
            activity = try Activity.request(
                attributes: RecordingActivityAttributes(meetingID: meetingID),
                content: ActivityContent(state: state, staleDate: nil),
                pushType: nil
            )
        } catch {
            throw LiveActivityError.unavailable
        }
    }

    nonisolated func update(_ state: RecordingActivityAttributes.ContentState) async {
        await activity?.update(ActivityContent(state: state, staleDate: nil))
    }

    nonisolated func endOrphans(except meetingID: String?) async {
        for orphan in Activity<RecordingActivityAttributes>.activities where orphan.attributes.meetingID != meetingID {
            await orphan.end(nil, dismissalPolicy: .immediate)
        }
    }

    nonisolated func end() async {
        await activity?.end(nil, dismissalPolicy: .immediate)
        activity = nil
    }
}
