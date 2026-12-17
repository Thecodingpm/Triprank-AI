import ActivityKit
import Foundation

@available(iOS 16.1, *)
public struct TripActivityAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    public var speed: Double
    public var distance: Double
    public var elapsedSeconds: Int
    public var speedUnit: String
    public var distanceUnit: String
    public var isPaused: Bool

    public init(
      speed: Double,
      distance: Double,
      elapsedSeconds: Int,
      speedUnit: String = "km/h",
      distanceUnit: String = "km",
      isPaused: Bool = false
    ) {
      self.speed = speed
      self.distance = distance
      self.elapsedSeconds = elapsedSeconds
      self.speedUnit = speedUnit
      self.distanceUnit = distanceUnit
      self.isPaused = isPaused
    }

    public var formattedSpeedValue: String {
      "\(Int(max(0, speed).rounded()))"
    }

    public var formattedDistanceValue: String {
      String(format: "%.1f", max(0, distance))
    }

    public var formattedElapsed: String {
      let total = max(0, elapsedSeconds)
      let hours = total / 3600
      let minutes = (total % 3600) / 60
      let seconds = total % 60
      if hours > 0 {
        return String(format: "%d:%02d:%02d", hours, minutes, seconds)
      }
      return String(format: "%02d:%02d", minutes, seconds)
    }
  }

  public var tripId: String
  public var startTimestamp: Date

  public init(tripId: String, startTimestamp: Date) {
    self.tripId = tripId
    self.startTimestamp = startTimestamp
  }
}
