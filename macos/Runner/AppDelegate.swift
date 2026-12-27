import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private var window: MainFlutterWindow? { mainFlutterWindow as? MainFlutterWindow }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    dressMenu()
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if !flag { window?.bringToFront() }
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
    let menu = NSMenu()
    menu.addItem(captureItem())
    return menu
  }

  @objc private func capture() { window?.capture() }

  private var spanish: Bool { Locale.preferredLanguages.first?.hasPrefix("es") ?? false }

  private func captureItem(key: String = "") -> NSMenuItem {
    let item = NSMenuItem(title: spanish ? "Apuntar algo" : "Quick Add", action: #selector(capture), keyEquivalent: key)
    item.target = self
    return item
  }

  private static let words = [
    "About Tiqotiqo": "Acerca de Tiqotiqo", "Services": "Servicios", "Hide Tiqotiqo": "Ocultar Tiqotiqo",
    "Hide Others": "Ocultar otros", "Show All": "Mostrar todo", "Quit Tiqotiqo": "Salir de Tiqotiqo", "Edit": "Edición",
    "Undo": "Deshacer", "Redo": "Rehacer", "Cut": "Cortar", "Copy": "Copiar", "Paste": "Pegar",
    "Paste and Match Style": "Pegar sin formato", "Delete": "Eliminar", "Select All": "Seleccionar todo", "View": "Visualización",
    "Enter Full Screen": "Usar pantalla completa", "Window": "Ventana", "Minimize": "Minimizar", "Zoom": "Zoom",
    "Bring All to Front": "Traer todo al frente", "Help": "Ayuda",
  ]

  private func dressMenu() {
    guard let bar = NSApp.mainMenu else { return }
    let file = NSMenuItem(title: spanish ? "Archivo" : "File", action: nil, keyEquivalent: "")
    let inside = NSMenu(title: file.title)
    inside.addItem(captureItem(key: "n"))
    inside.addItem(.separator())
    inside.addItem(NSMenuItem(title: spanish ? "Cerrar ventana" : "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w"))
    file.submenu = inside
    bar.insertItem(file, at: min(1, bar.items.count))
    dress(bar)
  }

  private func dress(_ menu: NSMenu) {
    let useless: Set = ["Preferences…", "Find", "Spelling and Grammar", "Spelling", "Substitutions", "Transformations", "Speech"]
    for item in menu.items where useless.contains(item.title) { menu.removeItem(item) }
    while let last = menu.items.last, last.isSeparatorItem { menu.removeItem(last) }
    for item in menu.items {
      let name = item.title.replacingOccurrences(of: "APP_NAME", with: "Tiqotiqo")
      item.title = spanish ? Self.words[name] ?? name : name
      if let sub = item.submenu {
        sub.title = item.title
        dress(sub)
      }
    }
  }
}
