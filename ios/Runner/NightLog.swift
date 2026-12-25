import Foundation

/// One JSON object per line, on disk before `write` returns, so a kill loses
/// at most the line in flight. The file shows up in the Files app.
enum NightLog {
  static var listener: (([String: Any]) -> Void)?

  static let file = FileManager.default
    .urls(for: .documentDirectory, in: .userDomainMask)[0]
    .appendingPathComponent("night-log.jsonl")

  private static let lock = NSLock()

  /// Records something the native side noticed, and tells the screen.
  static func write(_ event: String, _ data: [String: Any] = [:]) {
    // Written first and on its own line: inside `listener?(...)` it would be
    // skipped whenever no screen is listening.
    let entry = append(event, data)
    listener?(entry)
  }

  @discardableResult
  static func append(_ event: String, _ data: [String: Any]) -> [String: Any] {
    var entry = data
    entry["t"] = Int(Date().timeIntervalSince1970 * 1000)
    entry["up"] = Int(monotonicSeconds() * 1000)
    entry["e"] = event
    guard var line = try? JSONSerialization.data(withJSONObject: entry) else { return entry }
    line.append(0x0A)
    lock.withLock {
      createIfMissing()
      guard let handle = try? FileHandle(forWritingTo: file) else { return }
      defer { try? handle.close() }
      _ = try? handle.seekToEnd()
      try? handle.write(contentsOf: line)
    }
    return entry
  }

  static func createIfMissing() {
    if !FileManager.default.fileExists(atPath: file.path) {
      FileManager.default.createFile(atPath: file.path, contents: nil)
    }
  }

  static func clear() {
    lock.withLock { try? Data().write(to: file) }
  }
}

/// Keeps counting while the phone sleeps, and ignores clock changes.
func monotonicSeconds() -> TimeInterval {
  TimeInterval(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
}
