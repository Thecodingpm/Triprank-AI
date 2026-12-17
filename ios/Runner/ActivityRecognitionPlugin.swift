import Flutter
import CoreLocation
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
public class ActivityRecognitionPlugin: NSObject, FlutterPlugin, FlutterStreamHandler, CLLocationManagerDelegate {

    public static let shared = ActivityRecognitionPlugin()

    // -------------------------------------------------------------------------
    // Constants
    // -------------------------------------------------------------------------

    private static let methodChannelName = "com.trippulse.triprank/activity_detection"
    private static let eventChannelName  = "com.trippulse.triprank/activity_detection_events"
    private static let wakeGeofenceId    = "com.triprank.geofence.wake"
    private static let wakeGeofenceRadius: CLLocationDistance = 150.0
    private static let confidenceThreshold = 75

    // -------------------------------------------------------------------------
    // State
    // -------------------------------------------------------------------------

    private let activityManager = CMMotionActivityManager()
    private let locationManager = CLLocationManager()
    private var eventSink: FlutterEventSink?
    private var pendingWakePayload: [String: Any]?
    private var isRunning = false
    private var isRecordingActive = false
    private var needsPendingWakeGeofence = false

    private override init() {
        super.init()
        locationManager.delegate = self
        locationManager.allowsBackgroundLocationUpdates = true
        locationManager.pausesLocationUpdatesAutomatically = false
    }

    // -------------------------------------------------------------------------
    // Plugin registration
    // -------------------------------------------------------------------------

    public static func register(with registrar: FlutterPluginRegistrar) {
        let plugin = ActivityRecognitionPlugin.shared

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
        case "plantWakeGeofence":
            isRecordingActive = false
            plantWakeGeofence()
            result(nil)
        case "clearWakeGeofence":
            isRecordingActive = true
            needsPendingWakeGeofence = false
            clearWakeGeofences()
            result(nil)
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
        plantWakeGeofence()
        print("[NativeActivity] CMMotionActivityManager started + wake geofence armed")
        result(nil)
    }

    private func handleStop(result: @escaping FlutterResult) {
        if isRunning {
            activityManager.stopActivityUpdates()
            isRunning = false
        }
        isRecordingActive = false
        needsPendingWakeGeofence = false
        clearWakeGeofences()
        locationManager.stopMonitoringSignificantLocationChanges()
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
        if let pending = pendingWakePayload {
            pendingWakePayload = nil
            events(pending)
            print("[NativeActivity] Delivered queued background wake event")
        }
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

    // -------------------------------------------------------------------------
    // Terminated-App Background Wake-Up (150m Geofence + SLC)
    // -------------------------------------------------------------------------

    /// Called from AppDelegate when iOS relaunches a terminated app due to
    /// a location/geofence event (`UIApplication.LaunchOptionsKey.location`).
    public func handleBackgroundLocationLaunch() {
        print("[NativeActivity] Cold launch via iOS background location wake")
        isRecordingActive = false
        if locationManager.authorizationStatus == .authorizedAlways {
            locationManager.startMonitoringSignificantLocationChanges()
        }
        startActivityUpdatesIfNeeded()
        emitOrQueueWakeEvent()
    }

    public func plantWakeGeofence() {
        isRecordingActive = false
        let status = locationManager.authorizationStatus
        guard status == .authorizedAlways else { return }

        locationManager.startMonitoringSignificantLocationChanges()

        guard CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
            return
        }

        if let current = locationManager.location {
            plantWakeGeofence(at: current)
        } else {
            // Cold launch / fresh CLLocationManager may have nil cached location;
            // request a one-shot fix and plant as soon as didUpdateLocations fires.
            needsPendingWakeGeofence = true
            locationManager.requestLocation()
            print("[NativeActivity] No cached location yet — requested fix to arm 150m wake geofence")
        }
    }

    private func plantWakeGeofence(at location: CLLocation) {
        clearWakeGeofences()
        needsPendingWakeGeofence = false

        let wakeRegion = CLCircularRegion(
            center: location.coordinate,
            radius: ActivityRecognitionPlugin.wakeGeofenceRadius,
            identifier: ActivityRecognitionPlugin.wakeGeofenceId
        )
        wakeRegion.notifyOnExit = true
        wakeRegion.notifyOnEntry = false
        locationManager.startMonitoring(for: wakeRegion)
        print("[NativeActivity] Planted 150m wake geofence at \(location.coordinate)")
    }

    private func hasWakeGeofenceMonitored() -> Bool {
        return locationManager.monitoredRegions.contains {
            $0.identifier == ActivityRecognitionPlugin.wakeGeofenceId
        }
    }

    public func clearWakeGeofences() {
        for region in locationManager.monitoredRegions {
            if region.identifier == ActivityRecognitionPlugin.wakeGeofenceId {
                locationManager.stopMonitoring(for: region)
            }
        }
    }

    private func startActivityUpdatesIfNeeded() {
        guard !isRunning, CMMotionActivityManager.isActivityAvailable() else { return }
        activityManager.startActivityUpdates(to: .main) { [weak self] activity in
            guard let self = self, let activity = activity else { return }
            self.handleActivity(activity)
        }
        isRunning = true
    }

    private func emitOrQueueWakeEvent() {
        let payload: [String: Any] = [
            "type": "inVehicle",
            "confidence": 85,
            "timestamp": Int(Date().timeIntervalSince1970 * 1000)
        ]
        if let sink = eventSink {
            sink(payload)
        } else {
            pendingWakePayload = payload
        }
    }

    public func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) {
        if region.identifier == ActivityRecognitionPlugin.wakeGeofenceId {
            print("[NativeActivity] Exited wake geofence — waking drive detection")
            needsPendingWakeGeofence = false
            clearWakeGeofences()
            startActivityUpdatesIfNeeded()
            emitOrQueueWakeEvent()
        }
    }

    public func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        // Significant location change wake-up or one-shot requestLocation() response
        if !isRunning {
            startActivityUpdatesIfNeeded()
        }
        if !isRecordingActive,
           manager.authorizationStatus == .authorizedAlways,
           (needsPendingWakeGeofence || !hasWakeGeofenceMonitored()),
           let latest = locations.last {
            plantWakeGeofence(at: latest)
        }
    }

    public func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("[NativeActivity] CLLocationManager error: \(error.localizedDescription)")
    }

    public func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if isRunning,
           !isRecordingActive,
           manager.authorizationStatus == .authorizedAlways,
           !hasWakeGeofenceMonitored() {
            plantWakeGeofence()
        }
    }
}
