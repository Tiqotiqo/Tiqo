import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var voice: TiqoVoice?
  private(set) var island: IslandPanel?
  private var channel: FlutterMethodChannel?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    title = "Tiqotiqo"
    titleVisibility = .hidden
    titlebarAppearsTransparent = true
    contentMinSize = NSSize(width: 400, height: 480)
    let saved = UserDefaults.standard
    paint(light: saved.bool(forKey: "tiqoLight"), color: saved.string(forKey: "tiqoColor") ?? "#000000")
    if !setFrameUsingName("Tiqotiqo") {
      setContentSize(NSSize(width: 1240, height: 800))
      center()
    }
    setFrameAutosaveName("Tiqotiqo")

    RegisterGeneratedPlugins(registry: flutterViewController)

    let engine = flutterViewController.engine
    voice = TiqoVoice(messenger: engine.binaryMessenger)
    island = IslandPanel(engine: engine) { [weak self] in self?.bringToFront() }
    let window = FlutterMethodChannel(name: "tiqo/window", binaryMessenger: engine.binaryMessenger)
    window.setMethodCallHandler { [weak self] call, result in
      guard call.method == "look", let args = call.arguments as? [String: Any] else { return result(FlutterMethodNotImplemented) }
      let light = args["light"] as? Bool ?? false
      let color = args["color"] as? String ?? "#000000"
      UserDefaults.standard.set(light, forKey: "tiqoLight")
      UserDefaults.standard.set(color, forKey: "tiqoColor")
      self?.paint(light: light, color: color)
      result(nil)
    }
    channel = window

    super.awakeFromNib()
  }

  private func paint(light: Bool, color: String) {
    appearance = NSAppearance(named: light ? .aqua : .darkAqua)
    let v = UInt32(color.dropFirst(), radix: 16) ?? 0
    let ink = NSColor(srgbRed: CGFloat(v >> 16 & 255) / 255, green: CGFloat(v >> 8 & 255) / 255, blue: CGFloat(v & 255) / 255, alpha: 1)
    backgroundColor = ink
    (contentViewController as? FlutterViewController)?.backgroundColor = ink
  }

  func bringToFront() {
    NSApp.activate(ignoringOtherApps: true)
    if isMiniaturized { deminiaturize(nil) }
    makeKeyAndOrderFront(nil)
  }

  func capture() {
    if let island, island.isShowing { return island.capture() }
    bringToFront()
    channel?.invokeMethod("capture", arguments: nil)
  }
}
