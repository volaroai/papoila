import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var host: HostChannel?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    NightLog.write("process_started")
    Task {
      await SystemAlarm.shared.logState()
      await SystemAlarm.shared.watch()
    }
    for (name, event) in [
      (UIApplication.didEnterBackgroundNotification, "app_background"),
      (UIApplication.willEnterForegroundNotification, "app_foreground"),
      (UIApplication.willTerminateNotification, "app_terminating"),
      (UIApplication.didReceiveMemoryWarningNotification, "memory_warning"),
    ] {
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { _ in
        NightLog.write(event)
      }
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    host = HostChannel(messenger: engineBridge.applicationRegistrar.messenger())
  }
}
