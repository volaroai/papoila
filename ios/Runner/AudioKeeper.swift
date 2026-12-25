import AVFoundation
import WebRTC

/// Plays silence all night, and the alarm when asked.
///
/// iOS suspends an app that stops playing audio. The nursery sound stops the
/// moment contact is lost, which is exactly when this app has to stay awake to
/// ring. So one engine runs the whole time, and ringing only changes what it
/// plays. Nothing has to be started from the background.
///
/// Use from one queue only.
final class AudioKeeper {
  private var engine: AVAudioEngine?
  private let ringing = UnsafeMutablePointer<Bool>.allocate(capacity: 1)
  private var observers: [NSObjectProtocol] = []
  private let queue: DispatchQueue

  init(queue: DispatchQueue) {
    self.queue = queue
    ringing.initialize(to: false)
  }

  var isRinging: Bool { ringing.pointee }

  func start() {
    let session = RTCAudioSession.sharedInstance()
    session.lockForConfiguration()
    do {
      try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
      // Through WebRTC's wrapper, which counts users. Its own shutdown after a
      // lost connection then leaves the session active for us.
      try session.setActive(true)
    } catch {
      NightLog.write("audio_session_error", ["error": "\(error)"])
    }
    session.unlockForConfiguration()
    observe()
    startEngine(because: "start")
  }

  func stop() {
    observers.forEach(NotificationCenter.default.removeObserver)
    observers = []
    ringing.pointee = false
    engine?.stop()
    engine = nil
    let session = RTCAudioSession.sharedInstance()
    session.lockForConfiguration()
    try? session.setActive(false)
    session.unlockForConfiguration()
  }

  func ring(_ on: Bool) {
    ringing.pointee = on
    guard on else { return }
    keepRunning()
    NightLog.write("ringing", ["volume": AVAudioSession.sharedInstance().outputVolume])
  }

  /// Called often, because a call, Siri or a route change can stop the engine.
  func keepRunning() {
    if engine?.isRunning != true { startEngine(because: "stopped") }
  }

  private func startEngine(because reason: String) {
    engine?.stop()
    let engine = AVAudioEngine()
    let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    let source = Self.source(format: format, ringing: ringing)
    engine.attach(source)
    engine.connect(source, to: engine.mainMixerNode, format: format)
    self.engine = engine
    do {
      try AVAudioSession.sharedInstance().setActive(true)
      try engine.start()
      NightLog.write("audio_engine_started", ["reason": reason])
    } catch {
      NightLog.write("audio_engine_error", ["reason": reason, "error": "\(error)"])
    }
  }

  /// Two rising beeps and a pause every second, or silence.
  private static func source(
    format: AVAudioFormat, ringing: UnsafeMutablePointer<Bool>
  ) -> AVAudioSourceNode {
    let rate = format.sampleRate
    var frame = 0
    return AVAudioSourceNode(format: format) { _, _, count, buffers in
      let samples = UnsafeMutableAudioBufferListPointer(buffers)[0]
        .mData!.assumingMemoryBound(to: Float.self)
      for i in 0..<Int(count) {
        let time = Double(frame) / rate
        let pitch =
          switch time {
          case ..<0.2: 880.0
          case 0.25..<0.45: 1320.0
          default: 0.0
          }
        samples[i] = ringing.pointee ? Float(sin(2 * .pi * pitch * time)) * 0.9 : 0
        frame = (frame + 1) % Int(rate)
      }
      return noErr
    }
  }

  private func observe() {
    on(AVAudioSession.interruptionNotification) { [weak self] note in
      let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
      let began = raw == AVAudioSession.InterruptionType.began.rawValue
      NightLog.write("audio_interruption", ["began": began])
      if !began { self?.startEngine(because: "interruption_ended") }
    }
    on(.AVAudioEngineConfigurationChange) { [weak self] _ in self?.keepRunning() }
    on(AVAudioSession.mediaServicesWereResetNotification) { [weak self] _ in
      self?.startEngine(because: "media_services_reset")
    }
    on(AVAudioSession.routeChangeNotification) { _ in
      let outputs = AVAudioSession.sharedInstance().currentRoute.outputs.map(\.portType.rawValue)
      NightLog.write("audio_route", ["outputs": outputs])
    }
  }

  private func on(_ name: Notification.Name, _ act: @escaping (Notification) -> Void) {
    observers.append(
      NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) {
        [queue] note in queue.async { act(note) }
      })
  }
}
