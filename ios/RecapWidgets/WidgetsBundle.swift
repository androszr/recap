import SwiftUI
import WidgetKit

@main
struct RecapWidgetsBundle: WidgetBundle {
    var body: some Widget {
        RecordingLiveActivity()
        RecordControl()
        RecordWidget()
    }
}
