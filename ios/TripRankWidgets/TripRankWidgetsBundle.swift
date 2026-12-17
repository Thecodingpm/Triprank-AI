import SwiftUI
import WidgetKit

@main
struct TripRankWidgetsBundle: WidgetBundle {
  var body: some Widget {
    TripStreakHomeWidget()
    if #available(iOS 16.1, *) {
      TripLiveActivityWidget()
    }
  }
}
