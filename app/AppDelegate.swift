import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let mover = WindowMover()
    private let hotKeys = HotKeys()
    private var statusItem: NSStatusItem!
    private var unavailable: [String] = []
    private var asked = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.image = NSImage(systemSymbolName: "hammer.fill", accessibilityDescription: "Bloodsmith")
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        for action in Action.allCases {
            bind(action.key) { [weak self] in self?.run { $0.perform(action, on: $1) } }
        }
        bind(Shortcut.undoKey) { [weak self] in self?.run { $0.undo(on: $1) } }
        NSLog("Bloodsmith: %d shortcuts unavailable, Accessibility %@", unavailable.count, AXIsProcessTrusted() ? "on" : "off")

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let app { self?.mover.forget(pid: app.processIdentifier) }
        }
    }

    private func bind(_ key: (code: Int, label: String), handler: @escaping () -> Void) {
        if !hotKeys.register(key.code, modifiers: Shortcut.modifiers, handler: handler) {
            unavailable.append(Shortcut.label + key.label)
        }
    }

    private func run(_ body: (WindowMover, AXWindow) -> Bool) {
        guard AXIsProcessTrusted() else {
            // Ask once by itself; after that, only from the menu.
            if !asked { askForAccess() }
            return
        }
        guard let app = NSWorkspace.shared.frontmostApplication,
              let window = AXWindow.focused(pid: app.processIdentifier), body(mover, window) else {
            NSSound.beep()
            return
        }
    }

    @objc private func askForAccess() {
        asked = true
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    @objc private func chooseAction(_ item: NSMenuItem) {
        guard let action = Action(rawValue: UInt32(item.tag)) else { return }
        run { $0.perform(action, on: $1) }
    }

    @objc private func chooseUndo() { run { $0.undo(on: $1) } }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if !AXIsProcessTrusted() {
            add(to: menu, "Allow Accessibility Access…", #selector(askForAccess))
            menu.addItem(.separator())
        }
        for action in Action.allCases {
            if [.topLeft, .maximize, .nextDisplay].contains(action) { menu.addItem(.separator()) }
            add(to: menu, action.title, #selector(chooseAction), key: action.key.label).tag = Int(action.rawValue)
        }
        menu.addItem(.separator())
        add(to: menu, "Undo Last Move", #selector(chooseUndo), key: Shortcut.undoKey.label)
        if !unavailable.isEmpty {
            menu.addItem(.separator())
            menu.addItem(withTitle: "In use by another app: " + unavailable.joined(separator: " "), action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Bloodsmith", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }

    /// The shortcut is shown as text: a real key equivalent could fire twice.
    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ selector: Selector, key: String? = nil) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
        item.target = self
        if let key { item.badge = NSMenuItemBadge(string: Shortcut.label + key) }
        return item
    }
}
