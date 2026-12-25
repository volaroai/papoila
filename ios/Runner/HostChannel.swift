import AVFoundation
import AlarmKit
import Flutter
import UIKit
import UserNotifications

/// Answers lib/host.dart.
final class HostChannel {
  private static let notifications = "Notifications allowed"
  private static let systemAlarm = "System alarms allowed"
  private static let volume = "Volume at least half"
  private static let power = "Low Power Mode off"

  private let channel: FlutterMethodChannel
  private var brightnessBefore: CGFloat?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "night_test/host", binaryMessenger: messenger)
    UIDevice.current.isBatteryMonitoringEnabled = true
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
    NightLog.listener = { [channel] entry in
      DispatchQueue.main.async { channel.invokeMethod("event", arguments: entry) }
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    func value<T>(_ name: String) -> T { arguments[name] as! T }
    switch call.method {
    case "startNursery": Monitor.shared.startNursery(camera: value("camera"))
    case "startParent":
      Monitor.shared.startParent(
        appAlarm: value("appAlarm"), deadMan: value("deadMan"), rearm: value("rearm"),
        backupNotification: value("backupNotification"))
    case "stop": Monitor.shared.stop()
    // The iPhone has no lock screen card yet. It needs a Live Activity.
    case "card": break
    case "beat": Monitor.shared.beat()
    case "acknowledge": Monitor.shared.silence()
    case "testAlarm": Monitor.shared.testAlarm()
    case "fault": Monitor.shared.scheduleFault(value("kind"), after: value("after"))
    case "log": NightLog.append(value("event"), value("data"))
    case "clearLog": NightLog.clear()
    case "logPath":
      NightLog.createIfMissing()
      return result(NightLog.file.path)
    case "battery": return result(battery())
    case "phoneName": return result(UIDevice.current.name)
    case "appVersion":
      return result(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString"))
    case "openWebPage": UIApplication.shared.open(URL(string: value("address"))!)
    case "captureAnswer":
      return result(Self.captureAnswer(Self.media(value("name"))))
    case "askToCapture":
      let media = Self.media(value("name"))
      if Self.captureAnswer(media) == "refused" {
        UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
      } else {
        AVCaptureDevice.requestAccess(for: media) { _ in }
      }
    // Only the volume buttons may change it on an iPhone.
    case "raiseAlarmVolume": return result(false)
    case "setLanguage": Words.choose(arguments["code"] as? String)
    case "flashLevels": return result(Self.rearCamera?.hasTorch == true ? 100 : 0)
    case "torch", "film":
      do {
        try shine(arguments["level"] as? Double ?? arguments["flash"] as? Double)
      } catch {
        return result(FlutterError(code: "host", message: "\(error)", details: nil))
      }
    case "spotCrying": CryDetector.listen(arguments["track"] is String)
    case "cryScore": return result(CryDetector.score())
    case "screenLight": screenLight(arguments["level"] as? Double)
    case "checks":
      Task { @MainActor in result(await self.checks()) }
      return
    case "fixCheck":
      let name: String = value("name")
      Task { @MainActor in
        await self.fix(name)
        result(nil)
      }
      return
    default: return result(FlutterMethodNotImplemented)
    }
    result(nil)
  }

  private static func media(_ name: String) -> AVMediaType {
    name == "camera" ? .video : .audio
  }

  private static func captureAnswer(_ media: AVMediaType) -> String {
    switch AVCaptureDevice.authorizationStatus(for: media) {
    case .authorized: "granted"
    case .notDetermined: "notAsked"
    default: "refused"
    }
  }

  private static var rearCamera: AVCaptureDevice? {
    .default(.builtInWideAngleCamera, for: .video, position: .back)
  }

  /// Nil puts it out.
  private func shine(_ level: Double?) throws {
    guard let camera = Self.rearCamera else { return }
    try camera.lockForConfiguration()
    defer { camera.unlockForConfiguration() }
    guard let level else {
      camera.torchMode = .off
      return
    }
    // Zero is refused.
    try camera.setTorchModeOn(level: Float(max(level, 0.01)))
  }

  /// Nil hands the screen back.
  private func screenLight(_ level: Double?) {
    if let level {
      brightnessBefore = brightnessBefore ?? UIScreen.main.brightness
      UIScreen.main.brightness = level
    } else if let before = brightnessBefore {
      UIScreen.main.brightness = before
      brightnessBefore = nil
    }
  }

  private func battery() -> [String: Any] {
    let device = UIDevice.current
    return [
      "level": Int(device.batteryLevel * 100),
      "charging": device.batteryState == .charging || device.batteryState == .full,
      // iOS does not share the temperature, only how worried it is: 0 to 3.
      "thermal": ProcessInfo.processInfo.thermalState.rawValue,
    ]
  }

  @MainActor
  private func checks() async -> [String: Bool] {
    let settings = await UNUserNotificationCenter.current().notificationSettings()
    return [
      Self.notifications: settings.authorizationStatus == .authorized,
      Self.systemAlarm: AlarmManager.shared.authorizationState == .authorized,
      Self.volume: AVAudioSession.sharedInstance().outputVolume >= 0.5,
      Self.power: !ProcessInfo.processInfo.isLowPowerModeEnabled,
    ]
  }

  @MainActor
  private func fix(_ name: String) async {
    if name == Self.notifications {
      let center = UNUserNotificationCenter.current()
      if await center.notificationSettings().authorizationStatus == .notDetermined {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        return
      }
    }
    if name == Self.systemAlarm {
      if AlarmManager.shared.authorizationState == .notDetermined {
        _ = try? await AlarmManager.shared.requestAuthorization()
        return
      }
    }
    // Volume and Low Power Mode have no page an app may open.
    guard name == Self.notifications || name == Self.systemAlarm else { return }
    await UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!)
  }
}
