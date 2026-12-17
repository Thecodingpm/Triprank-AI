import Flutter
import UIKit

class SceneDelegate: FlutterSceneDelegate {
  override func scene(
    _ scene: UIScene,
    willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    if let appDelegate = UIApplication.shared.delegate as? AppDelegate,
       let engine = appDelegate.consumeBackgroundEngine(),
       let windowScene = scene as? UIWindowScene {
      let controller = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
      let window = UIWindow(windowScene: windowScene)
      window.rootViewController = controller
      self.window = window
      window.makeKeyAndVisible()
      _ = registerSceneLifeCycle(with: engine)
      return
    }
    super.scene(scene, willConnectTo: session, options: connectionOptions)
  }
}
