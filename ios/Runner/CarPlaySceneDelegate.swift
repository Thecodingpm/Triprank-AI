import UIKit
import CarPlay
import Flutter

@available(iOS 14.0, *)
class CarPlaySceneDelegate: UIResponder, CPTemplateApplicationSceneDelegate {

    private var interfaceController: CPInterfaceController?
    private var channel: FlutterMethodChannel?

    // Current display values
    private var speed: String = "0"
    private var distance: String = "0.0"
    private var duration: String = "00:00"
    private var tripStatus: String = "IDLE"

    // MARK: - CarPlay Lifecycle

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didConnect interfaceController: CPInterfaceController
    ) {
        self.interfaceController = interfaceController
        setupChannel()
        pushDashboard()
    }

    func templateApplicationScene(
        _ templateApplicationScene: CPTemplateApplicationScene,
        didDisconnectInterfaceController interfaceController: CPInterfaceController
    ) {
        channel?.invokeMethod("onCarPlayDisconnected", arguments: nil)
        self.interfaceController = nil
        self.channel = nil
    }

    // MARK: - Flutter Method Channel

    private func setupChannel() {
        guard let appDelegate = UIApplication.shared.delegate as? FlutterAppDelegate,
              let registrar = appDelegate.registrar(forPlugin: "CarPlayPlugin") else {
            return
        }

        channel = FlutterMethodChannel(
            name: "com.trippulse.carplay",
            binaryMessenger: registrar.messenger()
        )

        channel?.setMethodCallHandler { [weak self] call, result in
            guard let self = self else {
                result(FlutterMethodNotImplemented)
                return
            }

            switch call.method {
            case "updateTripData":
                if let args = call.arguments as? [String: Any] {
                    self.handleTripUpdate(args)
                }
                result(nil)
            case "isConnected":
                result(self.interfaceController != nil)
            default:
                result(FlutterMethodNotImplemented)
            }
        }

        // Notify Flutter that CarPlay is connected
        channel?.invokeMethod("onCarPlayConnected", arguments: nil)
    }

    // MARK: - Dashboard Template

    private func pushDashboard() {
        guard let controller = interfaceController else { return }
        let template = buildDashboardTemplate()
        controller.setRootTemplate(template, animated: true, completion: nil)
    }

    private func buildDashboardTemplate() -> CPListTemplate {
        // Metrics section
        let statusItem = CPListItem(
            text: "STATUS",
            detailText: tripStatus,
            image: UIImage(systemName: "car.fill")
        )

        let speedItem = CPListItem(
            text: "SPEED",
            detailText: "\(speed) KM/H",
            image: UIImage(systemName: "speedometer")
        )

        let distItem = CPListItem(
            text: "DISTANCE",
            detailText: "\(distance) KM",
            image: UIImage(systemName: "point.topleft.down.curvedto.point.filled.bottomright.up")
        )

        let durItem = CPListItem(
            text: "DURATION",
            detailText: duration,
            image: UIImage(systemName: "timer")
        )

        let metricsSection = CPListSection(items: [statusItem, speedItem, distItem, durItem])

        // Action section
        let isActive = tripStatus == "ACTIVE" || tripStatus == "ENDING"
        let actionItem: CPListItem

        if isActive {
            actionItem = CPListItem(
                text: "STOP TRIP",
                detailText: "End current trip",
                image: UIImage(systemName: "stop.circle.fill")
            )
            actionItem.handler = { [weak self] _, completion in
                self?.channel?.invokeMethod("onStopTrip", arguments: nil)
                completion()
            }
        } else {
            actionItem = CPListItem(
                text: "START TRIP",
                detailText: "Begin tracking",
                image: UIImage(systemName: "play.circle.fill")
            )
            actionItem.handler = { [weak self] _, completion in
                self?.channel?.invokeMethod("onStartTrip", arguments: nil)
                completion()
            }
        }

        let actionSection = CPListSection(items: [actionItem])

        return CPListTemplate(title: "TripPulse", sections: [metricsSection, actionSection])
    }

    // MARK: - Trip Data Updates

    private func handleTripUpdate(_ data: [String: Any]) {
        if let s = data["speed"] as? String { speed = s }
        if let d = data["distance"] as? String { distance = d }
        if let t = data["duration"] as? String { duration = t }
        if let st = data["status"] as? String { tripStatus = st }
        pushDashboard()
    }
}
