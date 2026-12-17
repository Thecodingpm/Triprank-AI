import Flutter
import UIKit
import WebKit
import CoreMotion
import CoreLocation

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

  private var backgroundEngine: FlutterEngine?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Background location wake: when iOS wakes a *terminated* app due to a geofence
    // exit or significant location change, no UIWindowScene is created, so we boot
    // a shared FlutterEngine in the background and re-arm CMMotionActivityManager
    // before Dart subscribes. If the user later opens the app, SceneDelegate
    // attaches this exact engine instead of creating a second isolate.
    if launchOptions?[UIApplication.LaunchOptionsKey.location] != nil {
      print("[AppDelegate] Terminated-app background location wake — booting background engine")
      ActivityRecognitionPlugin.shared.handleBackgroundLocationLaunch()
      startBackgroundEngineIfNeeded()
    }

    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func consumeBackgroundEngine() -> FlutterEngine? {
    let engine = backgroundEngine
    backgroundEngine = nil
    return engine
  }

  private func startBackgroundEngineIfNeeded() {
    guard backgroundEngine == nil else { return }
    let engine = FlutterEngine(name: "triprank_background")
    engine.run()
    registerAppPlugins(with: engine)
    backgroundEngine = engine
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    registerAppPlugins(with: engineBridge.pluginRegistry)
  }

  private func registerAppPlugins(with registry: FlutterPluginRegistry) {
    GeneratedPluginRegistrant.register(with: registry)
    // Chunk 4: Register native drive activity recognition plugin.
    // Uses the singleton so the same instance that may have already handled a
    // background wake-up above is the one wired to the Flutter engine.
    if let activityRegistrar = registry.registrar(forPlugin: "ActivityRecognitionPlugin") {
      ActivityRecognitionPlugin.register(with: activityRegistrar)
    }
    LiveActivityPlugin.shared.register(with: registry)

    if let showroomRegistrar = registry.registrar(forPlugin: "CarShowroomPlugin") {
      showroomRegistrar.register(
        CarShowroomViewFactory(registrar: showroomRegistrar),
        withId: "triprank/car_showroom_3d"
      )
    }
  }
}

private final class CarShowroomViewFactory: NSObject, FlutterPlatformViewFactory {
  private let registrar: FlutterPluginRegistrar

  init(registrar: FlutterPluginRegistrar) {
    self.registrar = registrar
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    return FlutterStandardMessageCodec.sharedInstance()
  }

  func create(
    withFrame frame: CGRect,
    viewIdentifier viewId: Int64,
    arguments args: Any?
  ) -> FlutterPlatformView {
    let params = args as? [String: Any]
    let initialAssetPath = params?["assetPath"] as? String
    return CarShowroomPlatformView(
      frame: frame,
      viewId: viewId,
      initialAssetPath: initialAssetPath,
      registrar: registrar
    )
  }
}

private final class CarShowroomPlatformView: NSObject, FlutterPlatformView, WKScriptMessageHandler {
  private let containerView: UIView
  private let webView: WKWebView
  private let channel: FlutterMethodChannel
  private let registrar: FlutterPluginRegistrar
  private var isHtmlLoaded = false
  private var pendingDataUri: String?

  init(
    frame: CGRect,
    viewId: Int64,
    initialAssetPath: String?,
    registrar: FlutterPluginRegistrar
  ) {
    self.registrar = registrar
    self.containerView = UIView(frame: frame)
    self.containerView.backgroundColor = .clear

    let config = WKWebViewConfiguration()
    let userContent = WKUserContentController()
    config.userContentController = userContent
    config.allowsInlineMediaPlayback = true

    self.webView = WKWebView(frame: containerView.bounds, configuration: config)
    self.webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    self.webView.isOpaque = false
    self.webView.backgroundColor = .clear
    self.webView.scrollView.isScrollEnabled = false
    self.webView.scrollView.bounces = false
    self.webView.scrollView.backgroundColor = .clear
    self.containerView.addSubview(self.webView)

    self.channel = FlutterMethodChannel(
      name: "triprank/car_showroom_3d_\(viewId)",
      binaryMessenger: registrar.messenger()
    )

    super.init()

    userContent.add(self, name: "showroom")

    self.channel.setMethodCallHandler { [weak self] call, result in
      guard let self = self else {
        result(nil)
        return
      }
      if call.method == "setModel",
         let args = call.arguments as? [String: Any],
         let assetPath = args["assetPath"] as? String {
        self.loadAssetModel(assetPath)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    loadViewerShell(initialDataUri: initialAssetPath.flatMap { glbDataUri(for: $0) })
  }

  deinit {
    webView.configuration.userContentController.removeScriptMessageHandler(forName: "showroom")
  }

  func view() -> UIView {
    return containerView
  }

  func userContentController(
    _ userContentController: WKUserContentController,
    didReceive message: WKScriptMessage
  ) {
    guard message.name == "showroom", let body = message.body as? String else { return }
    if body == "ready" {
      isHtmlLoaded = true
      if let queued = pendingDataUri {
        pendingDataUri = nil
        applyModelDataUri(queued)
      }
      channel.invokeMethod("onReady", arguments: nil)
    } else if body == "error" {
      channel.invokeMethod("onError", arguments: nil)
    }
  }

  private func glbDataUri(for assetPath: String) -> String? {
    let key = registrar.lookupKey(forAsset: assetPath)
    guard let bundlePath = Bundle.main.path(forResource: key, ofType: nil),
          let data = try? Data(contentsOf: URL(fileURLWithPath: bundlePath)) else {
      return nil
    }
    return "data:model/gltf-binary;base64,\(data.base64EncodedString())"
  }

  private func loadAssetModel(_ assetPath: String) {
    guard let dataUri = glbDataUri(for: assetPath) else {
      channel.invokeMethod("onError", arguments: nil)
      return
    }
    if !isHtmlLoaded {
      pendingDataUri = dataUri
      return
    }
    applyModelDataUri(dataUri)
  }

  private func applyModelDataUri(_ dataUri: String) {
    let escaped = dataUri
      .replacingOccurrences(of: "\\", with: "\\\\")
      .replacingOccurrences(of: "'", with: "\\'")
    let script = "if (window.__setCarModel) { window.__setCarModel('\(escaped)'); }"
    webView.evaluateJavaScript(script, completionHandler: nil)
  }

  private func loadViewerShell(initialDataUri: String?) {
    let srcAttr = initialDataUri.map { "src=\"\($0)\"" } ?? ""
    let html = """
    <!DOCTYPE html>
    <html>
    <head>
      <meta name="viewport" content="width=device-width, initial-scale=1.0, maximum-scale=1.0, user-scalable=no">
      <style>
        html, body {
          margin: 0;
          padding: 0;
          width: 100%;
          height: 100%;
          overflow: hidden;
          background: transparent;
        }
        model-viewer {
          width: 100%;
          height: 100%;
          background: transparent;
          --poster-color: transparent;
        }
      </style>
      <script type="module" src="https://ajax.googleapis.com/ajax/libs/model-viewer/3.5.0/model-viewer.min.js"
        onerror="window.webkit.messageHandlers.showroom.postMessage('error')"></script>
    </head>
    <body>
      <model-viewer
        id="mv"
        \(srcAttr)
        auto-rotate
        auto-rotate-delay="0"
        rotation-per-second="26deg"
        camera-controls
        disable-zoom
        interaction-prompt="none"
        camera-orbit="35deg 70deg 108%"
        min-camera-orbit="auto 45deg auto"
        max-camera-orbit="auto 88deg auto"
        shadow-intensity="0.7"
        shadow-softness="0.9"
        exposure="1.15"
        environment-image="neutral">
      </model-viewer>
      <script>
        const mv = document.getElementById('mv');
        mv.addEventListener('load', () => {
          window.webkit.messageHandlers.showroom.postMessage('ready');
        });
        mv.addEventListener('error', () => {
          window.webkit.messageHandlers.showroom.postMessage('error');
        });
        window.__setCarModel = (uri) => {
          mv.src = uri;
        };
      </script>
    </body>
    </html>
    """
    webView.loadHTMLString(html, baseURL: nil)
  }
}
