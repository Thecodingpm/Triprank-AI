import Flutter
import UIKit
import CoreMotion
import CoreLocation

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Background location wake: when iOS wakes a *terminated* app due to a geofence
    // exit or significant location change, we detect it here and hand off to
    // the native plugin so it can re-arm CMMotionActivityManager and queue
    // the initial "inVehicle" event before Dart is ready.
    if launchOptions?[UIApplication.LaunchOptionsKey.location] != nil {
      print("[AppDelegate] Terminated-app background location wake — forwarding to ActivityRecognitionPlugin")
      ActivityRecognitionPlugin.shared.handleBackgroundLocationLaunch()
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    // Chunk 4: Register native drive activity recognition plugin.
    // Uses the singleton so the same instance that may have already handled a
    // background wake-up above is the one wired to the Flutter engine.
    ActivityRecognitionPlugin.register(
      with: engineBridge.pluginRegistry.registrar(forPlugin: "ActivityRecognitionPlugin")!
    )
  }
}
