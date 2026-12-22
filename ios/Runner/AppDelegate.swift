import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate {
  private var deviceChannel: FlutterMethodChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    if let controller = window?.rootViewController as? FlutterViewController {
      deviceChannel = FlutterMethodChannel(
        name: "worship_chat/device",
        binaryMessenger: controller.binaryMessenger
      )
      deviceChannel?.setMethodCallHandler { call, result in
        switch call.method {
        case "isTablet":
          result(UIDevice.current.userInterfaceIdiom == .pad)
        case "disableNotifications":
          if UIDevice.current.userInterfaceIdiom == .pad {
            self.disableNotifications()
            result(true)
          } else {
            result(false)
          }
        case "printImage":
          guard let args = call.arguments as? [String: Any],
                let rawPath = args["path"] as? String else {
            result(false)
            return
          }
          let title = ((args["title"] as? String) ?? "Worship Chat Photo")
            .trimmingCharacters(in: .whitespacesAndNewlines)
          let cleanPath = rawPath
            .replacingOccurrences(of: "file://", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
          guard !cleanPath.isEmpty,
                FileManager.default.fileExists(atPath: cleanPath),
                let image = UIImage(contentsOfFile: cleanPath) else {
            result(false)
            return
          }
          DispatchQueue.main.async {
            let printInfo = UIPrintInfo(dictionary: nil)
            printInfo.outputType = .photo
            printInfo.jobName = title.isEmpty ? "Worship Chat Photo" : title
            let printController = UIPrintInteractionController.shared
            printController.printInfo = printInfo
            printController.printingItem = image
            printController.present(animated: true, completionHandler: nil)
            result(true)
          }
        default:
          result(FlutterMethodNotImplemented)
        }
      }
    }
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    if UIDevice.current.userInterfaceIdiom == .pad {
      // Run after launch observers, including plugins that register with APNS.
      DispatchQueue.main.async { self.disableNotifications() }
    }
    return launched
  }

  private func disableNotifications() {
    UIApplication.shared.unregisterForRemoteNotifications()
    UIApplication.shared.applicationIconBadgeNumber = 0
    let center = UNUserNotificationCenter.current()
    center.removeAllDeliveredNotifications()
    center.removeAllPendingNotificationRequests()
  }
}
