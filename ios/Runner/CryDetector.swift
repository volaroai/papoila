import AVFoundation
import CoreMedia
import SoundAnalysis
import WebRTC
import flutter_webrtc

/// Says how much the nursery sounds like crying, on this phone alone, with the
/// sound classifier built into iOS. No sound is stored or sent for it.
///
/// It listens beside the sound link and never in its way: the link's thread
/// only hands over buffers, and those that come while too many wait are dropped.
final class CryDetector: NSObject, RTCAudioRenderer, SNResultsObserving {
  private static let labels: Set<String> = ["baby_crying", "crying_sobbing"]
  private static let mostWaiting = 100  // buffers of 10 ms

  // Main thread only.
  private static var running: CryDetector?

  private let queue = DispatchQueue(label: "night_test.cry", qos: .utility)
  private let lock = NSLock()
  private var waiting = 0
  private var windows = 0
  private var best = 0.0
  private var second = 0.0
  private var failed = false

  // On `queue` only.
  private var analyzer: SNAudioStreamAnalyzer?
  private var format: AVAudioFormat?
  private var position: AVAudioFramePosition = 0

  static func listen(_ on: Bool) {
    if let running { AudioManager.sharedInstance().removeLocalAudioRenderer(running) }
    running = nil
    guard on else { return }
    let detector = CryDetector()
    AudioManager.sharedInstance().addLocalAudioRenderer(detector)
    running = detector
    NightLog.write("cry_started")
  }

  /// From 0 to 1, or nil when it cannot tell.
  static func score() -> Double? { running?.take() }

  /// The second highest score, because one odd window is often a creak or a
  /// cat. Mirrors CryScores in CryWindows.kt.
  private func take() -> Double? {
    lock.withLock {
      let result = failed || windows == 0 ? nil : second
      windows = 0
      best = 0
      second = 0
      return result
    }
  }

  func render(pcmBuffer: AVAudioPCMBuffer) {
    let dropped = lock.withLock {
      if failed || waiting >= Self.mostWaiting { return true }
      waiting += 1
      return false
    }
    if dropped { return }
    queue.async { [self] in
      analyze(pcmBuffer)
      lock.withLock { waiting -= 1 }
    }
  }

  private func analyze(_ buffer: AVAudioPCMBuffer) {
    do {
      if analyzer == nil || format != buffer.format {
        let request = try SNClassifySoundRequest(classifierIdentifier: .version1)
        request.windowDuration = CMTime(seconds: 0.975, preferredTimescale: 16_000)
        request.overlapFactor = 0.5
        let analyzer = SNAudioStreamAnalyzer(format: buffer.format)
        try analyzer.add(request, withObserver: self)
        self.analyzer = analyzer
        format = buffer.format
        position = 0
      }
      analyzer?.analyze(buffer, atAudioFramePosition: position)
      position += AVAudioFramePosition(buffer.frameLength)
    } catch {
      fail(error)
    }
  }

  func request(_ request: SNRequest, didProduce result: SNResult) {
    guard let result = result as? SNClassificationResult else { return }
    let score =
      result.classifications
      .filter { Self.labels.contains($0.identifier) }
      .map(\.confidence).max() ?? 0
    lock.withLock {
      windows += 1
      if score > best {
        second = best
        best = score
      } else if score > second {
        second = score
      }
    }
  }

  func request(_ request: SNRequest, didFailWithError error: Error) {
    fail(error)
  }

  private func fail(_ error: Error) {
    lock.withLock { failed = true }
    NightLog.write("cry_error", ["error": "\(error)"])
  }
}
