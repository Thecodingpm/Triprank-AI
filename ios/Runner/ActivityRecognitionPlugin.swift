import Flutter
import CoreMotion
import UIKit

/**
 * Chunk 4 — Native Low-Power Drive Detection (iOS)
 *
 * Uses CMMotionActivityManager to receive OS-native activity classification
 * (automotive / unknown / stationary / walking / cycling) without requiring
 * continuous high-accuracy GPS.
 *
 * Channels (must match Dart-side constants exactly):
 *   MethodChannel : com.trippulse.triprank/activity_detection
 *   EventChannel  : com.trippulse.triprank/activity_detection_events
 *
 * Confidence mapping
 *   CMMotionActivityConfidence.high   → 85
 *   CMMotionActivityConfidence.medium → 55
 *   CMMotionActivityConfidence.low    → 25
 *
 * Confidence threshold to emit "inVehicle" (not "uncertain"): 75
 */
public class ActivityRecognitionPlugin: NSObject, FlutterPlugin, FlutterStreamHandler {

    // -------------------------------------------------------------------------
    // Constants
    // -------------------------------------------------------------------------

    private static let methodChannelName = "com.trippulse.triprank/activity_detection"
    private static let eventChannelName  = "com.trippulse.triprank/activity_detection_events"
    private static let confidenceThreshold = 75

    // -------------------------------------------------------------------------
    // State
    // -------------------------------------------------------------------------

    private let activityManager = CMMotionActivityManager()
    private var eventSink: FlutterEventSink?
    private var isRunning = false

    // -------------------------------------------------------------------------
    // Plugin registration
    // -------------------------------------------------------------------------

    public static func register(with registrar: FlutterPluginRegistrar) {
        let plugin = ActivityRecognitionPlugin()

        let methodChannel = FlutterMethodChannel(
            name: methodChannelName,
            binaryMessenger: registrar.messenger()
        )
        registrar.addMethodCallDelegate(plugin, channel: methodChannel)

        let eventChannel = FlutterEventChannel(
            name: eventChannelName,
            binaryMessenger: registrar.messenger()
        )
        eventChannel.setStreamHandler(plugin)
    }

    // -------------------------------------------------------------------------
    // FlutterPlugin — method calls
    // -------------------------------------------------------------------------

    public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "requestActivityPermission":
            handleRequestPermission(result: result)
        case "startActivityRecognition":
            handleStart(result: result)
        case "stopActivityRecognition":
            handleStop(result: result)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func handleRequestPermission(result: @escaping FlutterResult) {
        guard CMMotionActivityManager.isActivityAvailable() else {
            result(false)
            return
        }
        // Trigger the system permission dialog by doing a short historical query.
        // If the user has already denied, we get motionActivityNotAuthorized.
        activityManager.queryActivityStarting(
            from: Date(timeIntervalSinceNow: -1),
            to: Date(),
            to: OperationQueue.main
        ) { _, error in
            if let nsError = error as NSError?,
               nsError.domain == CMErrorDomain,
               nsError.code == Int(CMErrorMotionActivityNotAuthorized.rawValue) {
                result(false)
            } else {
                result(true)
            }
        }
    }

    private func handleStart(result: @escaping FlutterResult) {
        guard !isRunning else {
            result(nil)
            return
        }
        guard CMMotionActivityManager.isActivityAvailable() else {
            result(FlutterError(code: "UNAVAILABLE",
                                message: "CMMotionActivityManager is not available on this device",
                                details: nil))
            return
        }

        activityManager.startActivityUpdates(to: .main) { [weak self] activity in
            guard let self = self, let activity = activity else { return }
            self.handleActivity(activity)
        }

        isRunning = true
        print("[NativeActivity] CMMotionActivityManager started")
        result(nil)
    }

    private func handleStop(result: @escaping FlutterResult) {
        guard isRunning else {
            result(nil)
            return
        }
        activityManager.stopActivityUpdates()
        isRunning = false
        print("[NativeActivity] CMMotionActivityManager stopped")
        result(nil)
    }

    // -------------------------------------------------------------------------
    // FlutterStreamHandler — EventChannel
    // -------------------------------------------------------------------------

    public func onListen(withArguments arguments: Any?,
                         eventSink events: @escaping FlutterEventSink) -> FlutterError? {
        eventSink = events
        print("[NativeActivity] EventChannel: Dart subscribed")
        return nil
    }

    public func onCancel(withArguments arguments: Any?) -> FlutterError? {
        eventSink = nil
        print("[NativeActivity] EventChannel: Dart unsubscribed")
        return nil
    }

    // -------------------------------------------------------------------------
    // Activity processing
    // -------------------------------------------------------------------------

    private func handleActivity(_ activity: CMMotionActivity) {
        let confidence = mapConfidence(activity.confidence)

        let type: String
        if activity.automotive {
            type = confidence >= ActivityRecognitionPlugin.confidenceThreshold
                ? "inVehicle"
                : "uncertain"
        } else if activity.stationary || activity.walking ||
                  activity.running || activity.cycling {
            type = "notInVehicle"
        } else {
            // unknown
            type = "uncertain"
        }

        let payload: [String: Any] = [
            "type"      : type,
            "confidence": confidence,
            "timestamp" : Int(Date().timeIntervalSince1970 * 1000)
        ]

        print("[NativeActivity] Activity: type=\(type) confidence=\(confidence)")
        eventSink?(payload)
    }

    private func mapConfidence(_ confidence: CMMotionActivityConfidence) -> Int {
        switch confidence {
        case .high:   return 85
        case .medium: return 55
        case .low:    return 25
        @unknown default: return 0
        }
    }
}
