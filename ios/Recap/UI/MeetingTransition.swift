import Foundation

/// How a row opens into its meeting: a zoom, or the system's plain slide under Reduce Motion.
enum MeetingTransition: Equatable {
    case zoom, standard

    static func choose(reduceMotion: Bool) -> MeetingTransition {
        reduceMotion ? .standard : .zoom
    }
}
