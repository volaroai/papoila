import AlarmKit
import AppIntents
import SwiftUI
import UserNotifications

/// The alarm that rings unless someone keeps postponing it.
///
/// iOS holds it, not this app. Whether it can be trusted is the main question
/// of this spike: developers report AlarmKit alarms arriving minutes late on
/// idle, locked iPhones (https://developer.apple.com/forums/thread/846063).
/// The optional notification is a second, independent system timer.
enum DeadManAlarm {
  private static let notification = "dead-man"

  static func arm(seconds: TimeInterval, withNotification: Bool) {
    let planned = Date(timeIntervalSinceNow: seconds)
    if withNotification { notify(id: notification, after: seconds) }
    Task {
      do {
        try await SystemAlarm.shared.postpone(to: planned)
        NightLog.write("deadman_armed", ["for": milliseconds(planned)])
      } catch {
        NightLog.write("deadman_error", ["error": "\(error)"])
      }
    }
  }

  static func cancel() {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [notification])
    center.removeAllDeliveredNotifications()
    Task { await SystemAlarm.shared.cancel() }
  }

  static func notify(id: String, after seconds: TimeInterval) {
    let content = UNMutableNotificationContent()
    content.title = Words.alarmTitle
    content.body = Words.alarmText
    content.sound = .default
    content.interruptionLevel = .timeSensitive
    let request = UNNotificationRequest(
      identifier: id,
      content: content,
      trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false))
    UNUserNotificationCenter.current().add(request) { error in
      if let error { NightLog.write("notification_error", ["error": "\(error)"]) }
    }
  }

  static func milliseconds(_ date: Date) -> Int { Int(date.timeIntervalSince1970 * 1000) }
}

nonisolated struct NightMetadata: AlarmMetadata {}

actor SystemAlarm {
  static let shared = SystemAlarm()

  /// Changes with every request, so a slow one cannot undo a newer one.
  private var request = 0

  func postpone(to date: Date) async throws {
    request += 1
    let mine = request
    let id = UUID()
    let alert = AlarmPresentation.Alert(
      title: LocalizedStringResource(stringLiteral: Words.alarmTitle),
      stopButton: AlarmButton(
        text: LocalizedStringResource(stringLiteral: Words.silence), textColor: .black, systemImageName: "bell.slash.fill"))
    let configuration = AlarmManager.AlarmConfiguration<NightMetadata>.alarm(
      schedule: .fixed(date),
      attributes: AlarmAttributes(
        presentation: AlarmPresentation(alert: alert), tintColor: .yellow),
      stopIntent: SilenceIntent())
    // The new alarm exists before the old one goes, so there is never a
    // moment without one.
    _ = try await AlarmManager.shared.schedule(id: id, configuration: configuration)
    if mine == request {
      try remove { $0 != id }
    } else {
      try remove { $0 == id }
    }
  }

  func cancel() {
    request += 1
    do {
      try remove { _ in true }
    } catch {
      NightLog.write("deadman_error", ["error": "\(error)"])
    }
  }

  private func remove(where matches: (UUID) -> Bool) throws {
    for alarm in try AlarmManager.shared.alarms where matches(alarm.id) {
      try AlarmManager.shared.cancel(id: alarm.id)
    }
  }

  /// Logs what iOS still holds. After a dead night this shows whether the
  /// alarm is ringing, overdue and never fired, or already dismissed.
  func logState() {
    let alarms = (try? AlarmManager.shared.alarms) ?? []
    let states = alarms.map { alarm -> [String: Any] in
      var state: [String: Any] = ["state": "\(alarm.state)"]
      if case .fixed(let date) = alarm.schedule {
        state["for"] = DeadManAlarm.milliseconds(date)
      }
      return state
    }
    NightLog.write("deadman_state", ["alarms": states])
  }

  /// Runs for the life of the app. It only sees alarms that fire while the app
  /// is alive, so a dead app needs the nursery phone as its witness.
  func watch() async {
    var ringing: Set<UUID> = []
    for await alarms in AlarmManager.shared.alarmUpdates {
      for alarm in alarms where alarm.state == .alerting && ringing.insert(alarm.id).inserted {
        var data: [String: Any] = [:]
        if case .fixed(let date) = alarm.schedule {
          data["lateMs"] = Int(-date.timeIntervalSinceNow * 1000)
        }
        NightLog.write("deadman_fired", data)
      }
    }
  }
}

/// Runs when the parent stops the system alarm, even if the app had died.
struct SilenceIntent: LiveActivityIntent {
  static let title: LocalizedStringResource = "Silence"

  func perform() async throws -> some IntentResult {
    NightLog.write("deadman_stopped")
    Monitor.shared.silence()
    return .result()
  }
}

/// The words of the alarm, in the language chosen in the app.
enum Words {
  private static let key = "alarm-language"

  /// Nil follows the phone.
  static func choose(_ code: String?) {
    UserDefaults.standard.set(code, forKey: key)
  }

  static var alarmTitle: String {
    pick(
      en: "Not listening to the nursery", fr: "La chambre n’est plus écoutée",
      pt: "O quarto não está a ser ouvido")
  }

  static var alarmText: String {
    pick(
      en: "Check on your baby, then open the app.",
      fr: "Allez voir votre bébé, puis ouvrez l’app.",
      pt: "Vai ver o bebé e depois abre a app.")
  }

  static var silence: String {
    pick(en: "Silence", fr: "Couper le son", pt: "Silenciar")
  }

  private static func pick(en: String, fr: String, pt: String) -> String {
    let wanted = [UserDefaults.standard.string(forKey: key)].compactMap { $0 }
      + Locale.preferredLanguages
    for language in wanted {
      if language.hasPrefix("en") { return en }
      if language.hasPrefix("fr") { return fr }
      if language.hasPrefix("pt") { return pt }
    }
    return en
  }
}
