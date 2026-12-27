import ActivityKit
import Flutter
import UIKit
import UserNotifications

final class TiqoLive: NSObject {
  private static let doneId = "tiqo.focus.done"
  private let channel: FlutterMethodChannel
  private var lessons: [String: Any]?
  private var pending: Task<Void, Never>?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "tiqo/live", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
    NotificationCenter.default.addObserver(self, selector: #selector(touched), name: LiveStore.changed, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(front), name: UIApplication.didBecomeActiveNotification, object: nil)
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "focus":
      let value = Self.json(call.arguments as? String)
      LiveStore.write(value, key: LiveStore.focusKey)
      UserDefaults.standard.removeObject(forKey: LiveStore.touchedKey)
      alarm(value)
      if #available(iOS 16.2, *) { show(value) }
      result(nil)
    case "classes":
      lessons = Self.json(call.arguments as? String)
      if #available(iOS 16.2, *) { showLesson() }
      result(nil)
    case "take":
      let touched = UserDefaults.standard.string(forKey: LiveStore.touchedKey)
      UserDefaults.standard.removeObject(forKey: LiveStore.touchedKey)
      result(touched)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static func json(_ raw: String?) -> [String: Any]? {
    guard let data = raw?.data(using: .utf8) else { return nil }
    return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
  }

  @objc private func touched() {
    guard let said = UserDefaults.standard.string(forKey: LiveStore.touchedKey) else { return }
    alarm(LiveStore.read())
    channel.invokeMethod("touched", arguments: said) { reply in
      if !(reply is FlutterError), (reply as? NSObject) !== FlutterMethodNotImplemented { UserDefaults.standard.removeObject(forKey: LiveStore.touchedKey) }
    }
  }

  @objc private func front() {
    if #available(iOS 16.2, *) { showLesson() }
  }

  private func alarm(_ s: [String: Any]?) {
    let center = UNUserNotificationCenter.current()
    center.removePendingNotificationRequests(withIdentifiers: [Self.doneId])
    guard let s, s["running"] as? Bool == true, LiveStore.number(s["total"]) > 0 else { return }
    let since = Date(timeIntervalSince1970: LiveStore.number(s["since"]) / 1000)
    let left = LiveStore.number(s["total"]) - LiveStore.number(s["elapsed"]) - Date().timeIntervalSince(since)
    guard left > 1 else { return }
    let content = UNMutableNotificationContent()
    content.title = s["doneTitle"] as? String ?? ""
    content.body = s["doneText"] as? String ?? ""
    content.sound = .default
    content.userInfo = ["NotificationId": 7103]
    if #available(iOS 15.0, *) { content.interruptionLevel = .timeSensitive }
    center.add(UNNotificationRequest(identifier: Self.doneId, content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)))
  }

  @available(iOS 16.2, *)
  private func show(_ s: [String: Any]?) {
    let before = pending
    pending = Task {
      await before?.value
      guard let s else { return await LiveStore.endFocus() }
      await Self.put(.focus, LiveStore.state(s), stale: { $0.running ? $0.end : nil })
    }
  }

  @available(iOS 16.2, *)
  private static func put(_ kind: TiqoLiveAttributes.Kind, _ state: TiqoLiveAttributes.ContentState, stale: (TiqoLiveAttributes.ContentState) -> Date?) async {
    let content = ActivityContent(state: state, staleDate: stale(state), relevanceScore: kind == .focus ? 100 : 50)
    if let open = Activity<TiqoLiveAttributes>.activities.first(where: { $0.attributes.kind == kind && ($0.activityState == .active || $0.activityState == .stale) }) {
      await open.update(content)
    } else if ActivityAuthorizationInfo().areActivitiesEnabled {
      _ = try? Activity.request(attributes: TiqoLiveAttributes(kind: kind), content: content, pushType: nil)
    }
  }

  @available(iOS 16.2, *)
  private func showLesson() {
    let now = Date()
    func at(_ x: [String: Any], _ key: String) -> Date { Date(timeIntervalSince1970: LiveStore.number(x[key]) / 1000) }
    let items = lessons?["items"] as? [[String: Any]] ?? []
    let on = items.last { now >= at($0, "start").addingTimeInterval(-20 * 60) && now < at($0, "end") }
    let before = pending
    pending = Task {
      await before?.value
      guard let on else {
        for a in Activity<TiqoLiveAttributes>.activities where a.attributes.kind == .lesson { await a.end(nil, dismissalPolicy: .immediate) }
        return
      }
      let start = at(on, "start"), end = at(on, "end")
      var s = TiqoLiveAttributes.ContentState()
      s.title = on["title"] as? String ?? ""
      s.sub = on["sub"] as? String ?? ""
      s.color = Int(LiveStore.number(on["color"]))
      s.start = now >= start ? start : now
      s.end = now >= start ? end : start
      await Self.put(.lesson, s, stale: { $0.end })
    }
  }
}
