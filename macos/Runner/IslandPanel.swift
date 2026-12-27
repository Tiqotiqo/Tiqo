import Cocoa
import FlutterMacOS
import ObjectiveC

final class IslandPanel: NSObject, NSWindowDelegate {
  private static let size = NSSize(width: 680, height: 460)

  private let engine: FlutterEngine
  private let channel: FlutterMethodChannel
  private let showApp: () -> Void
  private var panel: Panel?
  private var controller: FlutterViewController?
  private var monitors: [Any] = []
  private var shape: NSBezierPath?
  private var hidden = false

  init(engine: FlutterEngine, showApp: @escaping () -> Void) {
    self.engine = engine
    self.showApp = showApp
    channel = FlutterMethodChannel(name: "tiqo/island", binaryMessenger: engine.binaryMessenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }
    NotificationCenter.default.addObserver(self, selector: #selector(place), name: NSApplication.didChangeScreenParametersNotification, object: nil)
  }

  var isShowing: Bool { panel != nil && !hidden }

  func capture() { channel.invokeMethod("capture", arguments: nil) }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "open":
      result(open())
    case "close":
      close()
      result(nil)
    case "shape":
      if let data = call.arguments as? FlutterStandardTypedData, data.type == .int32 { setShape(data.data) }
      result(nil)
    case "keyboard":
      keyboard(call.arguments as? Bool ?? false)
      result(nil)
    case "app":
      showApp()
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func open() -> Any {
    if let controller { return controller.viewIdentifier }
    guard class_getInstanceVariable(FlutterEngine.self, "_multiViewEnabled") != nil else {
      return FlutterError(code: "unsupported", message: "This Flutter engine can't host a second view", details: nil)
    }
    engine.setValue(true, forKey: "multiViewEnabled")
    let view = FlutterViewController(engine: engine, nibName: nil, bundle: nil)
    view.backgroundColor = .clear

    let p = Panel(contentRect: NSRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    p.isOpaque = false
    p.backgroundColor = .clear
    p.hasShadow = false
    p.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
    p.collectionBehavior = [.canJoinAllSpaces, .stationary, .ignoresCycle]
    p.hidesOnDeactivate = false
    p.isMovable = false
    p.isReleasedWhenClosed = false
    p.acceptsMouseMovedEvents = true
    p.ignoresMouseEvents = true
    p.delegate = self

    let drop = DropView(frame: NSRect(origin: .zero, size: Self.size))
    drop.send = { [weak self] method, value in self?.channel.invokeMethod(method, arguments: value) }
    view.view.frame = drop.bounds
    view.view.autoresizingMask = [.width, .height]
    drop.addSubview(view.view)
    p.contentView = drop

    controller = view
    panel = p
    place()
    p.orderFrontRegardless()
    watchMouse()
    return view.viewIdentifier
  }

  private func close() {
    monitors.forEach(NSEvent.removeMonitor)
    monitors = []
    shape = nil
    hidden = false
    panel?.delegate = nil
    panel?.orderOut(nil)
    panel?.contentView = nil
    panel = nil
    controller = nil
  }

  @objc private func place() {
    guard let panel else { return }
    var notch = 0.0
    var screen = NSScreen.screens.first
    if #available(macOS 12.0, *) {
      if let own = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }), let left = own.auxiliaryTopLeftArea, let right = own.auxiliaryTopRightArea {
        screen = own
        notch = Double(own.frame.width - left.width - right.width)
      }
    }
    guard let frame = screen?.frame else { return }
    panel.setFrame(NSRect(x: (frame.midX - Self.size.width / 2).rounded(), y: frame.maxY - Self.size.height, width: Self.size.width, height: Self.size.height), display: true)
    channel.invokeMethod("notch", arguments: notch)
  }


  private func setShape(_ data: Data) {
    guard let panel else { return }
    let scale = panel.backingScaleFactor
    let v = data.withUnsafeBytes { raw in Array(raw.bindMemory(to: Int32.self)) }
    guard v.count >= 6 else {
      shape = nil
      return track()
    }
    let path = NSBezierPath()
    for i in stride(from: 0, to: v.count - 1, by: 2) {
      let p = NSPoint(x: CGFloat(v[i]) / scale, y: Self.size.height - CGFloat(v[i + 1]) / scale)
      if i == 0 { path.move(to: p) } else { path.line(to: p) }
    }
    path.close()
    shape = path
    track()
  }

  private func watchMouse() {
    let kinds: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged]
    if let m = NSEvent.addGlobalMonitorForEvents(matching: kinds, handler: { [weak self] _ in self?.track() }) { monitors.append(m) }
    if let m = NSEvent.addLocalMonitorForEvents(matching: kinds, handler: { [weak self] event in
      self?.track()
      return event
    }) { monitors.append(m) }
  }

  private func track() {
    guard let panel else { return }
    let at = panel.convertPoint(fromScreen: NSEvent.mouseLocation)
    let through = !(shape?.contains(at) ?? false)
    if panel.ignoresMouseEvents != through { panel.ignoresMouseEvents = through }
  }


  private func keyboard(_ take: Bool) {
    guard let panel else { return }
    panel.typing = take
    if take {
      panel.makeKey()
      if let view = controller?.view { panel.makeFirstResponder(view) }
    } else if panel.isKeyWindow {
      panel.resignKey()
      if NSApp.isActive { NSApp.mainWindow?.makeKey() }
    }
  }

  func windowDidResignKey(_ notification: Notification) {
    guard let panel, panel.typing else { return }
    panel.typing = false
    channel.invokeMethod("typing", arguments: false)
  }

  func windowDidChangeOcclusionState(_ notification: Notification) {
    guard let panel else { return }
    let now = !panel.occlusionState.contains(.visible)
    guard now != hidden else { return }
    hidden = now
    channel.invokeMethod("hidden", arguments: now)
  }
}

private final class Panel: NSPanel {
  var typing = false
  override var canBecomeKey: Bool { typing }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

private final class DropView: NSView {
  var send: ((String, Any?) -> Void)?

  override init(frame: NSRect) {
    super.init(frame: frame)
    registerForDraggedTypes([.fileURL, .string])
  }

  required init?(coder: NSCoder) { nil }

  private func at(_ info: NSDraggingInfo) -> [Double] {
    let p = convert(info.draggingLocation, from: nil)
    return [Double(p.x), Double(bounds.height - p.y)]
  }

  override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation { draggingUpdated(sender) }

  override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
    send?("drag", at(sender))
    return .copy
  }

  override func draggingExited(_ sender: NSDraggingInfo?) { send?("drag", nil) }

  override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    let board = sender.draggingPasteboard
    let files = (board.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []).map(\.path)
    let text = files.isEmpty ? board.string(forType: .string) ?? "" : ""
    let p = at(sender)
    send?("drop", ["files": files, "text": text, "x": p[0], "y": p[1]] as [String: Any])
    return !files.isEmpty || !text.isEmpty
  }
}
