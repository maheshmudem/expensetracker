import Flutter
import UIKit
import UserNotifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    // Lets flutter_local_notifications present reminders in the foreground.
    UNUserNotificationCenter.current().delegate = self as UNUserNotificationCenterDelegate
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "DeviceIntegrity") {
      let channel = FlutterMethodChannel(
        name: "expensetracker/device_integrity",
        binaryMessenger: registrar.messenger()
      )
      channel.setMethodCallHandler { call, result in
        if call.method == "isCompromised" {
          result(AppDelegate.isJailbroken())
        } else {
          result(FlutterMethodNotImplemented)
        }
      }
    }
  }

  /// Best-effort jailbreak check. Only drives a warning; never blocks the app.
  private static func isJailbroken() -> Bool {
    #if targetEnvironment(simulator)
      return false
    #else
      let paths = [
        "/Applications/Cydia.app", "/Applications/Sileo.app",
        "/Library/MobileSubstrate/MobileSubstrate.dylib", "/bin/bash",
        "/usr/sbin/sshd", "/etc/apt", "/private/var/lib/apt/", "/var/jb",
      ]
      if paths.contains(where: { FileManager.default.fileExists(atPath: $0) }) {
        return true
      }
      // A sandboxed app must not be able to write outside its container.
      let probe = "/private/jb_probe_\(UUID().uuidString)"
      do {
        try "x".write(toFile: probe, atomically: true, encoding: .utf8)
        try? FileManager.default.removeItem(atPath: probe)
        return true
      } catch {
        return false
      }
    #endif
  }
}
