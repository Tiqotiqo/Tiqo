import ActivityKit
import AppIntents
import Foundation

@available(iOS 16.2, *)
struct TiqoLiveAttributes: ActivityAttributes {
  struct ContentState: Codable, Hashable {
    var running = true
    var title = ""
    var sub = ""
    var color = 0
    var start = Date()
    var end: Date?
    var held = 0
    var fraction = 0.0
    var strict = false
    var pause = ""
    var resume = ""
    var finish = ""
    var doneTitle = ""
  }

  enum Kind: String, Codable, Hashable { case focus, lesson }
  var kind: Kind
}

enum LiveStore {
  static let focusKey = "tiqoLiveFocus"
  static let touchedKey = "tiqoLiveTouched"
  static let changed = Notification.Name("tiqoLiveTouched")

  static func read() -> [String: Any]? {
    guard let raw = UserDefaults.standard.string(forKey: focusKey), let data = raw.data(using: .utf8) else { return nil }
    return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
  }

  static func write(_ value: [String: Any]?, key: String) {
    guard let value, let data = try? JSONSerialization.data(withJSONObject: value) else {
      UserDefaults.standard.removeObject(forKey: key)
      return
    }
    UserDefaults.standard.set(String(data: data, encoding: .utf8), forKey: key)
  }

  static func number(_ value: Any?) -> Double { (value as? NSNumber)?.doubleValue ?? 0 }

  @available(iOS 16.2, *)
  static func state(_ s: [String: Any], now: Date = Date()) -> TiqoLiveAttributes.ContentState {
    var out = TiqoLiveAttributes.ContentState()
    let running = s["running"] as? Bool ?? false
    let total = number(s["total"])
    let since = Date(timeIntervalSince1970: number(s["since"]) / 1000)
    let done = number(s["elapsed"]) + (running ? now.timeIntervalSince(since) : 0)
    out.running = running
    out.title = s["title"] as? String ?? ""
    out.sub = (running ? s["sub"] : s["paused"]) as? String ?? ""
    out.color = Int(number(s["color"]))
    out.start = now.addingTimeInterval(-done)
    out.end = total > 0 ? now.addingTimeInterval(max(0, total - done)) : nil
    out.held = Int(total > 0 ? max(0, total - done) : done)
    out.fraction = total > 0 ? min(1, max(0, done / total)) : 0
    out.strict = s["strict"] as? Bool ?? false
    out.pause = s["pause"] as? String ?? ""
    out.resume = s["resume"] as? String ?? ""
    out.finish = s["finish"] as? String ?? ""
    out.doneTitle = s["doneTitle"] as? String ?? ""
    return out
  }

  @available(iOS 16.2, *)
  static func touch(_ action: String) async {
    guard var s = read() else { return await endFocus() }
    let now = Date()
    let since = Date(timeIntervalSince1970: number(s["since"]) / 1000)
    if s["running"] as? Bool == true { s["elapsed"] = Int(number(s["elapsed"]) + now.timeIntervalSince(since)) }
    let ms = Int(now.timeIntervalSince1970 * 1000)
    s["since"] = ms
    s["running"] = action == "resume"
    write(["running": action == "resume", "elapsed": Int(number(s["elapsed"])), "since": ms, "finish": action == "finish"], key: touchedKey)
    if action == "finish" {
      write(nil, key: focusKey)
      await endFocus()
    } else {
      write(s, key: focusKey)
      let next = state(s)
      for a in Activity<TiqoLiveAttributes>.activities where a.attributes.kind == .focus {
        await a.update(ActivityContent(state: next, staleDate: next.running ? next.end : nil))
      }
    }
    await MainActor.run { NotificationCenter.default.post(name: changed, object: nil) }
  }

  @available(iOS 16.2, *)
  static func endFocus() async {
    for a in Activity<TiqoLiveAttributes>.activities where a.attributes.kind == .focus {
      await a.end(nil, dismissalPolicy: .immediate)
    }
  }
}

@available(iOS 17.0, *)
struct PauseFocusIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Pause Focus"
  static var isDiscoverable = false
  func perform() async throws -> some IntentResult {
    await LiveStore.touch("pause")
    return .result()
  }
}

@available(iOS 17.0, *)
struct ResumeFocusIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Resume Focus"
  static var isDiscoverable = false
  func perform() async throws -> some IntentResult {
    await LiveStore.touch("resume")
    return .result()
  }
}

@available(iOS 17.0, *)
struct FinishFocusIntent: LiveActivityIntent {
  static var title: LocalizedStringResource = "Finish Focus"
  static var isDiscoverable = false
  func perform() async throws -> some IntentResult {
    await LiveStore.touch("finish")
    return .result()
  }
}
