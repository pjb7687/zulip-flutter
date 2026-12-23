import Cocoa
import FlutterMacOS
import ServiceManagement

// The Mac app's window and its own settings, as the Windows runner has them
// (windows/runner/flutter_window.cpp): the channel zulip/window (title,
// sounds, the Dock's bounce, the menu bar icon, opening at login, the More
// tab's desktop settings). Closing the window keeps the app in the menu bar
// while that is on.
class MainFlutterWindow: NSWindow, NSWindowDelegate {
  private var statusItem: NSStatusItem?
  private let openItem = NSMenuItem(title: "Open", action: #selector(openFromMenu), keyEquivalent: "")
  private let quitItem = NSMenuItem(title: "Quit", action: #selector(quitFromMenu), keyEquivalent: "")
  private var sounds: [String: NSSound] = [:]
  private let defaults = UserDefaults.standard

  /// Set while ending the app, so closing the window does not hide it.
  var quitting = false

  private func setting(_ name: String, _ fallback: Bool) -> Bool {
    defaults.object(forKey: name) as? Bool ?? fallback
  }

  private var closeToTray: Bool { setting("closeToTray", true) }

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    self.setFrameAutosaveName("ZulipWindow")
    self.minSize = NSSize(width: 720, height: 520)

    RegisterGeneratedPlugins(registry: flutterViewController)

    let channel = FlutterMethodChannel(
      name: "zulip/window", binaryMessenger: flutterViewController.engine.binaryMessenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
    // Rich text on the pasteboard (lib/ui/rich_clipboard.dart): a message copied as its Markdown and
    // its HTML; rich text to paste, as HTML.
    let clipboard = FlutterMethodChannel(
      name: "zulip/clipboard", binaryMessenger: flutterViewController.engine.binaryMessenger)
    clipboard.setMethodCallHandler { call, result in
      let pasteboard = NSPasteboard.general
      switch call.method {
      case "writeRich":
        let args = call.arguments as? [String: Any]
        pasteboard.clearContents()
        pasteboard.setString(args?["html"] as? String ?? "", forType: .html)
        pasteboard.setString(args?["text"] as? String ?? "", forType: .string)
        result(nil)
      case "readHtml":
        result(pasteboard.string(forType: .html))
      default:
        result(FlutterMethodNotImplemented)
      }
    }
    delegate = self
    openItem.target = self
    quitItem.target = self
    if closeToTray { addStatusItem() }

    // Opening at login is on at first; after that, as the user leaves it.
    if !setting("startupDefaulted", false) {
      setStartsAtLogin(true)
      defaults.set(true, forKey: "startupDefaulted")
    }

    super.awakeFromNib()
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if !quitting && closeToTray {
      orderOut(nil)
      return false
    }
    return true
  }

  func reveal() {
    NSApp.activate(ignoringOtherApps: true)
    if isMiniaturized { deminiaturize(nil) }
    makeKeyAndOrderFront(nil)
  }

  @objc private func openFromMenu() { reveal() }

  @objc private func quitFromMenu() {
    quitting = true
    NSApp.terminate(nil)
  }

  private func addStatusItem() {
    guard statusItem == nil else { return }
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    if let icon = NSImage(named: NSImage.applicationIconName)?.copy() as? NSImage {
      icon.size = NSSize(width: 18, height: 18)
      item.button?.image = icon
    }
    item.button?.toolTip = Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String
    let menu = NSMenu()
    menu.addItem(openItem)
    menu.addItem(NSMenuItem.separator())
    menu.addItem(quitItem)
    item.menu = menu
    statusItem = item
  }

  private func removeStatusItem() {
    if let item = statusItem { NSStatusBar.system.removeStatusItem(item) }
    statusItem = nil
  }

  private var startsAtLogin: Bool {
    if #available(macOS 13.0, *) { return SMAppService.mainApp.status == .enabled }
    return false
  }

  private func setStartsAtLogin(_ on: Bool) {
    guard #available(macOS 13.0, *) else { return }
    do {
      if on {
        try SMAppService.mainApp.register()
      } else {
        try SMAppService.mainApp.unregister()
      }
    } catch {
      NSLog("open at login: \(error)")
    }
  }

  /// One of the notification sounds, from the app's Flutter assets.
  private func play(_ name: String) {
    if let sound = sounds[name] {
      sound.stop()
      sound.play()
      return
    }
    let url = Bundle.main.bundleURL.appendingPathComponent(
      "Contents/Frameworks/App.framework/Resources/flutter_assets/assets/sounds/\(name).wav")
    guard let sound = NSSound(contentsOf: url, byReference: true) else { return }
    sounds[name] = sound
    sound.play()
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    switch call.method {
    case "title":
      if let title = call.arguments as? String { self.title = title }
      result(nil)
    case "sound":
      // One of the notification sounds, by its name: zulip_ and letters,
      // digits or _ only, so it names a file in assets/sounds and nothing else.
      if let name = call.arguments as? String, name.hasPrefix("zulip_"), name.count < 64,
        name.allSatisfy({ ("a"..."z").contains($0) || ("0"..."9").contains($0) || $0 == "_" })
      {
        play(name)
      }
      result(nil)
    case "flash":
      // The Dock icon bounces once while the app is not the one in use.
      if !NSApp.isActive { NSApp.requestUserAttention(.informationalRequest) }
      result(nil)
    case "quit":
      // After the answer: the call returns before the app goes.
      result(nil)
      DispatchQueue.main.async {
        self.quitting = true
        NSApp.terminate(nil)
      }
    case "show":
      reveal()
      result(nil)
    case "tray":
      if let map = call.arguments as? [String: Any] {
        if let open = map["open"] as? String { openItem.title = open }
        if let quit = map["quit"] as? String { quitItem.title = quit }
      }
      result(nil)
    case "settings":
      result([
        "closeToTray": closeToTray,
        "startup": startsAtLogin,
        "notifications": setting("notifications", true),
        "notifyWhileActive": setting("notifyWhileActive", false),
      ])
    case "set":
      guard let map = call.arguments as? [String: Any], let name = map["name"] as? String,
        let value = map["value"] as? Bool
      else {
        result(FlutterError(code: "bad-arguments", message: nil, details: nil))
        return
      }
      switch name {
      case "closeToTray":
        defaults.set(value, forKey: "closeToTray")
        if value {
          addStatusItem()
        } else {
          removeStatusItem()
          reveal()
        }
      case "startup":
        setStartsAtLogin(value)
      case "notifications", "notifyWhileActive":
        defaults.set(value, forKey: name)
      default:
        break
      }
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
