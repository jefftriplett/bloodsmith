import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let mover = WindowMover()
    private let hotKeys = HotKeys()
    private let picker = GridPicker()
    private var watcher: ConfigWatcher?
    private var statusItem: NSStatusItem!
    private var config: Config!
    private var problem: String?
    private var unavailable: [String] = []
    private var asked = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        reload()
        watcher = ConfigWatcher { [weak self] in self?.reload() }

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let app { self?.mover.forget(pid: app.processIdentifier) }
        }
    }

    // MARK: Config

    /// A broken config never takes the shortcuts away: the last good one stays.
    private func reload() {
        problem = nil
        do {
            let hasOwn = FileManager.default.fileExists(atPath: Config.userFile.path)
            config = try Config.load(hasOwn ? Config.userFile : Config.defaultFile)
        } catch {
            problem = "\(error)"
            NSLog("Bloodsmith: config: %@", "\(error)")
            if config == nil {
                do { config = try Config.load(Config.defaultFile) } catch { fatalError("bundled config: \(error)") }
            }
        }

        picker.close()
        hotKeys.unregisterAll()
        unavailable = config.hotkeys.filter { hotkey in
            !hotKeys.register(hotkey.code, modifiers: hotkey.carbonModifiers) { [weak self] in self?.run(hotkey) }
        }.map(\.keys)
        statusItem.button?.image = NSImage(
            systemSymbolName: problem == nil ? "hammer.fill" : "exclamationmark.triangle.fill",
            accessibilityDescription: problem == nil ? "Bloodsmith" : "Bloodsmith: config problem")
        NSLog("Bloodsmith: %d shortcuts, %d unavailable, Accessibility %@",
              config.hotkeys.count, unavailable.count, AXIsProcessTrusted() ? "on" : "off")
    }

    @objc private func editConfig() {
        let file = Config.userFile
        do {
            if !FileManager.default.fileExists(atPath: file.path) {
                try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
                try FileManager.default.copyItem(at: Config.defaultFile, to: file)
            }
            try Process.run(URL(fileURLWithPath: "/usr/bin/open"), arguments: ["-t", file.path])
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    // MARK: Commands

    private func run(_ hotkey: Config.Hotkey) {
        if hotkey.command == .reload { return reload() }
        if hotkey.command == .grid, picker.isOpen { return picker.close() }
        guard AXIsProcessTrusted() else {
            // Ask once by itself; after that, only from the menu.
            if !asked { askForAccess() }
            return
        }
        guard let app = NSWorkspace.shared.frontmostApplication,
              let window = AXWindow.focused(pid: app.processIdentifier), let frame = window.frame else {
            return NSSound.beep()
        }
        switch hotkey.command {
        case .grid:
            picker.open(window: frame, config: config) { [weak self] target in
                if self?.mover.move(window, to: target) != true { NSSound.beep() }
            }
        case .undo:
            if !mover.undo(on: window) { NSSound.beep() }
        default:
            if !mover.perform(hotkey, on: window, config: config) { NSSound.beep() }
        }
    }

    @objc private func askForAccess() {
        asked = true
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    @objc private func chooseHotkey(_ item: NSMenuItem) {
        guard config.hotkeys.indices.contains(item.tag) else { return }
        run(config.hotkeys[item.tag])
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        if let problem {
            menu.addItem(withTitle: "Config problem, still using the last good one:", action: nil, keyEquivalent: "")
            menu.addItem(withTitle: problem, action: nil, keyEquivalent: "")
            menu.addItem(.separator())
        }
        if !AXIsProcessTrusted() {
            add(to: menu, "Allow Accessibility Access…", #selector(askForAccess))
            menu.addItem(.separator())
        }
        for (i, hotkey) in config.hotkeys.enumerated() {
            // Shown as text: a real key equivalent could fire twice.
            let item = add(to: menu, hotkey.title, #selector(chooseHotkey))
            item.tag = i
            item.badge = NSMenuItemBadge(string: hotkey.keys)
        }
        if !unavailable.isEmpty {
            menu.addItem(.separator())
            menu.addItem(withTitle: "Could not register: " + unavailable.joined(separator: ", "), action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        add(to: menu, "Edit Config…", #selector(editConfig))
        menu.addItem(withTitle: "Quit Bloodsmith", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ selector: Selector) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
        item.target = self
        return item
    }
}
