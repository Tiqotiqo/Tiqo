import AVFoundation
import Speech

#if os(macOS)
import FlutterMacOS
#else
import Flutter
#endif

final class TiqoVoice: NSObject, AVSpeechSynthesizerDelegate {
  private let channel: FlutterMethodChannel
  private let mouth = AVSpeechSynthesizer()
  private var engine: AVAudioEngine?
  private var request: SFSpeechAudioBufferRecognitionRequest?
  private var task: SFSpeechRecognitionTask?
  private var quiet: Timer?
  private var turn = 0
  private var last = ""

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "tiqo/voice", binaryMessenger: messenger)
    super.init()
    mouth.delegate = self
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any]
    let lang = args?["lang"] as? String ?? "en"
    switch call.method {
    case "can":
      result(["speak": true, "hear": hearing()] as [String: Any])
    case "speak":
      speak(args?["text"] as? String ?? "", lang, args?["rate"] as? Double ?? 1)
      result(true)
    case "hush":
      mouth.stopSpeaking(at: .immediate)
      letGo()
      result(nil)
    case "listen":
      allowed { [weak self] ok in
        guard let self else { return result(nil) }
        guard ok else {
          self.send("deaf", "permission")
          return result(nil)
        }
        do {
          try self.listen(lang, device: args?["device"] as? Bool ?? false)
          result(nil)
        } catch {
          self.close()
          result(FlutterError(code: "listen", message: error.localizedDescription, details: nil))
        }
      }
    case "finish":
      stopMic()
      request?.endAudio()
      result(nil)
    case "drop":
      close()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func send(_ method: String, _ value: Any?) {
    if Thread.isMainThread {
      channel.invokeMethod(method, arguments: value)
    } else {
      DispatchQueue.main.async { self.channel.invokeMethod(method, arguments: value) }
    }
  }

  private func locale(_ lang: String) -> Locale {
    if let mine = Locale.preferredLanguages.first, mine.hasPrefix(lang) { return Locale(identifier: mine) }
    return Locale(identifier: lang == "es" ? "es-ES" : "en-US")
  }

  private func recognizer(_ lang: String) -> SFSpeechRecognizer? {
    SFSpeechRecognizer(locale: locale(lang)) ?? SFSpeechRecognizer(locale: Locale(identifier: lang == "es" ? "es-ES" : "en-US"))
  }

  private func hearing() -> String {
    guard let r = recognizer(Locale.preferredLanguages.first?.hasPrefix("es") == true ? "es" : "en") else { return "none" }
    return r.supportsOnDeviceRecognition ? "device" : "service"
  }


  private func speak(_ text: String, _ lang: String, _ rate: Double) {
    mouth.stopSpeaking(at: .immediate)
    #if os(iOS)
    try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
    try? AVAudioSession.sharedInstance().setActive(true)
    #endif
    let u = AVSpeechUtterance(string: text)
    u.voice = AVSpeechSynthesisVoice(language: locale(lang).identifier.replacingOccurrences(of: "_", with: "-"))
      ?? AVSpeechSynthesisVoice(language: lang == "es" ? "es-ES" : "en-US")
    u.rate = min(AVSpeechUtteranceMaximumSpeechRate, AVSpeechUtteranceDefaultSpeechRate * Float(1 + (rate - 1) * 0.35))
    mouth.speak(u)
  }

  private func spoken() {
    letGo()
    send("spoken", nil)
  }

  private func letGo() {
    #if os(iOS)
    if engine == nil { try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation) }
    #endif
  }

  func speechSynthesizer(_ s: AVSpeechSynthesizer, didFinish u: AVSpeechUtterance) { spoken() }

  func speechSynthesizer(_ s: AVSpeechSynthesizer, didCancel u: AVSpeechUtterance) {}


  private func allowed(_ then: @escaping (Bool) -> Void) {
    SFSpeechRecognizer.requestAuthorization { status in
      guard status == .authorized else { return DispatchQueue.main.async { then(false) } }
      AVCaptureDevice.requestAccess(for: .audio) { ok in DispatchQueue.main.async { then(ok) } }
    }
  }

  private func listen(_ lang: String, device: Bool) throws {
    close()
    turn += 1
    let me = turn
    last = ""
    guard let r = recognizer(lang), r.isAvailable else {
      send("deaf", "service")
      return
    }
    #if os(iOS)
    let session = AVAudioSession.sharedInstance()
    try session.setCategory(.record, mode: .measurement, options: .duckOthers)
    try session.setActive(true, options: .notifyOthersOnDeactivation)
    #endif
    let q = SFSpeechAudioBufferRecognitionRequest()
    q.shouldReportPartialResults = true
    q.requiresOnDeviceRecognition = device
    let e = AVAudioEngine()
    let input = e.inputNode
    let format = input.outputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else {
      send("deaf", "audio")
      return
    }
    input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
      q.append(buffer)
      let level = Self.level(buffer)
      DispatchQueue.main.async { if self?.turn == me { self?.send("level", level) } }
    }
    engine = e
    request = q
    e.prepare()
    try e.start()
    rest(me, 8)
    task = r.recognitionTask(with: q) { [weak self] found, error in
      DispatchQueue.main.async {
        guard let self, self.turn == me else { return }
        if let found {
          self.last = found.bestTranscription.formattedString
          if found.isFinal { return self.heard() }
          self.send("partial", self.last)
          self.rest(me, 1.6)
        }
        if error != nil { self.heard() }
      }
    }
  }

  private func rest(_ me: Int, _ seconds: TimeInterval) {
    quiet?.invalidate()
    quiet = Timer.scheduledTimer(withTimeInterval: seconds, repeats: false) { [weak self] _ in
      guard let self, self.turn == me else { return }
      if self.last.isEmpty {
        self.heard()
      } else {
        self.stopMic()
        self.request?.endAudio()
      }
    }
  }

  private func heard() {
    let text = last
    close()
    if text.isEmpty { send("deaf", "silence") } else { send("heard", text) }
  }

  private static func level(_ b: AVAudioPCMBuffer) -> Double {
    guard let data = b.floatChannelData?[0], b.frameLength > 0 else { return -2 }
    var sum: Float = 0
    for i in 0..<Int(b.frameLength) { sum += data[i] * data[i] }
    let db = 20 * log10(max(sqrt(sum / Float(b.frameLength)), 0.000_01))
    return Double(min(10, max(-2, (db + 50) / 40 * 12 - 2)))
  }

  private func stopMic() {
    quiet?.invalidate()
    quiet = nil
    guard let e = engine else { return }
    engine = nil
    e.inputNode.removeTap(onBus: 0)
    e.stop()
    #if os(iOS)
    try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    #endif
  }

  private func close() {
    turn += 1
    stopMic()
    task?.cancel()
    task = nil
    request = nil
  }

  func hush() {
    mouth.stopSpeaking(at: .immediate)
    close()
  }
}
