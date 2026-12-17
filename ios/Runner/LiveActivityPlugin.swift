import ActivityKit
import Flutter
import Foundation
import WidgetKit

final class LiveActivityPlugin: NSObject {
  static let shared = LiveActivityPlugin()

  private static let appGroupId = "group.com.trippulse.tripPulseAi"
  private static let liveActivityChannelName = "triprank/live_activity"
  private static let homeWidgetChannelName = "triprank/home_widget"

  private var liveActivityChannel: FlutterMethodChannel?
  private var homeWidgetChannel: FlutterMethodChannel?

  func register(with registry: FlutterPluginRegistry) {
    if let liveRegistrar = registry.registrar(forPlugin: "TripLiveActivityPlugin") {
      let channel = FlutterMethodChannel(
        name: Self.liveActivityChannelName,
        binaryMessenger: liveRegistrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleLiveActivityCall(call, result: result)
      }
      self.liveActivityChannel = channel
    }

    if let widgetRegistrar = registry.registrar(forPlugin: "TripHomeWidgetPlugin") {
      let channel = FlutterMethodChannel(
        name: Self.homeWidgetChannelName,
        binaryMessenger: widgetRegistrar.messenger()
      )
      channel.setMethodCallHandler { [weak self] call, result in
        self?.handleHomeWidgetCall(call, result: result)
      }
      self.homeWidgetChannel = channel
    }
  }

  // MARK: - Live Activity MethodChannel

  private func handleLiveActivityCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "isSupported":
      result(availabilityPayload())

    case "requestPermission":
      // ActivityKit authorization is managed by the OS; checking authorization
      // state avoids crashing on unsupported OS versions or disabled settings.
      result(availabilityPayload())

    case "startActivity":
      let args = call.arguments as? [String: Any] ?? [:]
      startActivity(args: args, result: result)

    case "updateActivity":
      let args = call.arguments as? [String: Any] ?? [:]
      updateActivity(args: args, result: result)

    case "endActivity":
      endActivity(result: result)

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func availabilityPayload() -> [String: Any] {
    if #available(iOS 16.1, *) {
      let enabled = ActivityAuthorizationInfo().areActivitiesEnabled
      return ["supported": true, "enabled": enabled]
    }
    return ["supported": false, "enabled": false]
  }

  private func startActivity(args: [String: Any], result: @escaping FlutterResult) {
    guard #available(iOS 16.1, *) else {
      result(["started": false, "reason": "unsupported_os"])
      return
    }
    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      result(["started": false, "reason": "permission_denied"])
      return
    }

    let tripId = (args["tripId"] as? String) ?? UUID().uuidString
    let startMs = (args["startTimeMs"] as? NSNumber)?.doubleValue ?? Date().timeIntervalSince1970 * 1000.0
    let startDate = Date(timeIntervalSince1970: startMs / 1000.0)
    let state = makeContentState(from: args)

    Task { @MainActor in
      // End any lingering activities from an earlier session before starting a new one.
      for existing in Activity<TripActivityAttributes>.activities {
        if #available(iOS 16.2, *) {
          await existing.end(nil, dismissalPolicy: .immediate)
        } else {
          await existing.end(dismissalPolicy: .immediate)
        }
      }

      let attributes = TripActivityAttributes(
        tripId: tripId,
        startTimestamp: startDate
      )
      do {
        let activity: Activity<TripActivityAttributes>
        if #available(iOS 16.2, *) {
          let content = ActivityContent(
            state: state,
            staleDate: Date().addingTimeInterval(60 * 5)
          )
          activity = try Activity.request(
            attributes: attributes,
            content: content,
            pushType: nil
          )
        } else {
          activity = try Activity.request(
            attributes: attributes,
            contentState: state,
            pushType: nil
          )
        }
        result(["started": true, "activityId": activity.id])
      } catch {
        result(["started": false, "reason": error.localizedDescription])
      }
    }
  }

  private func updateActivity(args: [String: Any], result: @escaping FlutterResult) {
    guard #available(iOS 16.1, *) else {
      result(false)
      return
    }
    let state = makeContentState(from: args)
    Task { @MainActor in
      let active = Activity<TripActivityAttributes>.activities
      guard !active.isEmpty else {
        result(false)
        return
      }
      for activity in active {
        if #available(iOS 16.2, *) {
          let content = ActivityContent(
            state: state,
            staleDate: Date().addingTimeInterval(60 * 5)
          )
          await activity.update(content)
        } else {
          await activity.update(using: state)
        }
      }
      result(true)
    }
  }

  private func endActivity(result: @escaping FlutterResult) {
    guard #available(iOS 16.1, *) else {
      result(false)
      return
    }
    Task { @MainActor in
      for activity in Activity<TripActivityAttributes>.activities {
        if #available(iOS 16.2, *) {
          await activity.end(nil, dismissalPolicy: .immediate)
        } else {
          await activity.end(dismissalPolicy: .immediate)
        }
      }
      result(true)
    }
  }

  @available(iOS 16.1, *)
  private func makeContentState(from args: [String: Any]) -> TripActivityAttributes.ContentState {
    let speed = (args["speed"] as? NSNumber)?.doubleValue ?? 0.0
    let distance = (args["distance"] as? NSNumber)?.doubleValue ?? 0.0
    let elapsedSeconds = (args["elapsedSeconds"] as? NSNumber)?.intValue ?? 0
    let speedUnit = (args["speedUnit"] as? String) ?? "km/h"
    let distanceUnit = (args["distanceUnit"] as? String) ?? "km"
    let isPaused = (args["isPaused"] as? NSNumber)?.boolValue ?? false

    return TripActivityAttributes.ContentState(
      speed: speed,
      distance: distance,
      elapsedSeconds: elapsedSeconds,
      speedUnit: speedUnit,
      distanceUnit: distanceUnit,
      isPaused: isPaused
    )
  }

  // MARK: - Home Screen Widget MethodChannel

  private func handleHomeWidgetCall(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "updateWidgetData":
      guard let args = call.arguments as? [String: Any] else {
        result(false)
        return
      }
      guard let defaults = UserDefaults(suiteName: Self.appGroupId) else {
        result(false)
        return
      }
      if let streakDays = (args["streakDays"] as? NSNumber)?.intValue {
        defaults.set(streakDays, forKey: "widget_streak_days")
      }
      if let totalTrips = (args["totalTrips"] as? NSNumber)?.intValue {
        defaults.set(totalTrips, forKey: "widget_total_trips")
      }
      if let overallScore = (args["overallScore"] as? NSNumber)?.doubleValue {
        defaults.set(overallScore, forKey: "widget_overall_score")
      }
      if let lastTripDistance = (args["lastTripDistance"] as? NSNumber)?.doubleValue {
        defaults.set(lastTripDistance, forKey: "widget_last_trip_distance")
      }
      if let distanceUnit = args["distanceUnit"] as? String {
        defaults.set(distanceUnit, forKey: "widget_distance_unit")
      }
      if let lastTripScore = (args["lastTripScore"] as? NSNumber)?.doubleValue {
        defaults.set(lastTripScore, forKey: "widget_last_trip_score")
      }
      if let lastTripAddress = args["lastTripAddress"] as? String {
        defaults.set(lastTripAddress, forKey: "widget_last_trip_address")
      }
      defaults.synchronize()

      if #available(iOS 14.0, *) {
        WidgetCenter.shared.reloadAllTimelines()
      }
      result(true)

    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
