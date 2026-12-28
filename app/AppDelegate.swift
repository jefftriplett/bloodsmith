import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let mover = WindowMover()
    private let hotKeys = HotKeys()
    private let picker = GridPicker()
    private let toast = Toast()
    private let sheet = CheatSheet()
    private let hints = WindowHints()
    private var watcher: ConfigWatcher?
    private var statusItem: NSStatusItem!
    private var config: Config!
    private var problem: String?
    private var unavailable: [String] = []
    private var missingApps: [String] = []
    private var checks: [SetupCheck] = []
    private var setupTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu

        reload()
        watcher = ConfigWatcher { [weak self] in self?.reloadAndTell() }
        // macOS does not announce access changes, so look every two seconds.
        setupTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refreshSetup() }
        setupTimer?.tolerance = 1

        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let app { self?.mover.forget(pid: app.processIdentifier) }
        }
    }

    /// Opening the app again shows the setup window, since a menu bar manager
    /// may be hiding the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        DispatchQueue.main.async { [weak self] in self?.showSetup() }
        return false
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

        toast.theme = Theme.named(config.theme)
        picker.close()
        sheet.close()
        hints.close()
        hotKeys.unregisterAll()
        unavailable = config.hotkeys.filter { hotkey in
            !hotKeys.register(hotkey.code, modifiers: hotkey.carbonModifiers) { [weak self] in self?.run(hotkey) }
        }.map(\.keys)
        missingApps = AppToggle.missing(in: config)
        refreshSetup()
        NSLog("Bloodsmith: %d shortcuts, %d unavailable, Accessibility %@",
              config.hotkeys.count, unavailable.count, AXIsProcessTrusted() ? "on" : "off")
    }

    // MARK: Setup

    private func refreshSetup() {
        let now = Setup.checks(configProblem: problem, unavailable: unavailable, missingApps: missingApps)
        guard now != checks else { return }
        checks = now
        let broken = now.first { $0.level == .problem }
        let label = broken.map { "Bloodsmith: \($0.title)" } ?? "Bloodsmith"
        statusItem.button?.image = NSImage(
            systemSymbolName: broken == nil ? "hammer.fill" : "exclamationmark.triangle.fill", accessibilityDescription: label)
        statusItem.button?.toolTip = label
    }

    @objc private func showSetup() {
        if let open = NSApp.modalWindow { return open.orderFrontRegardless() }
        refreshSetup()
        let marks: [SetupCheck.Level: String] = [.ok: "✅", .note: "ℹ️", .warning: "⚠️", .problem: "❌"]
        let alert = NSAlert()
        alert.messageText = checks.contains { $0.level == .problem } ? "Bloodsmith needs attention" : "Bloodsmith is ready"
        alert.informativeText = checks.map { check in
            "\(marks[check.level]!) \(check.title)" + (check.detail.isEmpty ? "" : "\n\(check.detail)")
        }.joined(separator: "\n\n")
        let trusted = AXIsProcessTrusted()
        if !trusted { alert.addButton(withTitle: "Fix Accessibility Access") }
        alert.addButton(withTitle: "OK")
        alert.window.level = .floating
        NSApp.activate()
        if alert.runModal() == .alertFirstButtonReturn, !trusted { fixAccess() }
    }

    private func reloadAndTell() {
        reload()
        if let problem {
            toast.show("Config not reloaded: \(problem)", symbol: "exclamationmark.triangle.fill", seconds: 4)
        } else if !unavailable.isEmpty {
            toast.show("Config reloaded, but could not register \(unavailable.joined(separator: ", "))",
                       symbol: "exclamationmark.triangle.fill", seconds: 4)
        } else {
            toast.show("Config reloaded", symbol: "checkmark.circle.fill")
        }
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

    @objc private func toggleLogin() {
        do {
            try LoginItem.set(!LoginItem.isOn)
            toast.show("Start at login: \(LoginItem.state)", symbol: "power", seconds: 2)
        } catch {
            NSAlert(error: error).runModal()
        }
    }

    // MARK: Commands

    private func run(_ hotkey: Config.Hotkey) {
        // Any shortcut closes the sheet and the hints, and still does its own job.
        let sheetWasOpen = sheet.isOpen, hintsWereOpen = hints.isOpen
        sheet.close()
        hints.close()
        if hotkey.command == .cheatSheet {
            picker.close()
            if !sheetWasOpen { sheet.open(config.hotkeys, theme: Theme.named(config.theme)) }
            return
        }
        if hotkey.command == .reload { return reloadAndTell() }
        if hotkey.command == .app { return toggle(hotkey.title) }
        if hotkey.command == .grid, picker.isOpen { return picker.close() }
        guard AXIsProcessTrusted() else {
            refreshSetup()
            toast.show("Accessibility access is off. Open Bloodsmith again to fix it.",
                       symbol: "exclamationmark.triangle.fill", seconds: 4)
            return NSSound.beep()
        }
        if hotkey.command == .hints {
            picker.close()
            guard !hintsWereOpen, let app = NSWorkspace.shared.frontmostApplication else { return }
            if !hints.open(for: app, theme: Theme.named(config.theme)) {
                toast.show("\(app.localizedName ?? "This app") has no windows here", symbol: "macwindow", seconds: 2)
            }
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
        case .restore:
            if !mover.restore(window) { NSSound.beep() }
        default:
            if !mover.perform(hotkey, on: window, config: config) { NSSound.beep() }
        }
    }

    /// Only ever runs when chosen by the user. The list can hold an entry from an
    /// older build that looks on but no longer matches, and asking again does not
    /// replace it. So clear Bloodsmith's own entry first.
    @objc private func fixAccess() {
        guard !AXIsProcessTrusted() else { return refreshSetup() }
        guard Setup.clearAccessibilityEntry() else {
            toast.show("Could not clear the old entry. Remove Bloodsmith with the minus button, then add it again.",
                       symbol: "exclamationmark.triangle.fill", seconds: 6)
            NSWorkspace.shared.open(Setup.accessibilityPane)
            return
        }
        _ = AXIsProcessTrustedWithOptions([kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary)
    }

    /// Needs no Accessibility access.
    private func toggle(_ name: String) {
        picker.close()
        let found = AppToggle.toggle(name) { [weak self] why in
            self?.toast.show("Could not open \(name): \(why)", symbol: "exclamationmark.triangle.fill", seconds: 4)
        }
        if !found { toast.show("Could not find an app named \(name)", symbol: "questionmark.app.fill", seconds: 3) }
    }

    @objc private func chooseHotkey(_ item: NSMenuItem) {
        guard config.hotkeys.indices.contains(item.tag) else { return }
        run(config.hotkeys[item.tag])
    }

    // MARK: Menu

    func menuNeedsUpdate(_ menu: NSMenu) {
        refreshSetup()
        menu.removeAllItems()
        if let problem {
            menu.addItem(withTitle: "Config problem, still using the last good one:", action: nil, keyEquivalent: "")
            menu.addItem(withTitle: problem, action: nil, keyEquivalent: "")
            menu.addItem(.separator())
        }
        if !AXIsProcessTrusted() {
            add(to: menu, "Fix Accessibility Access…", #selector(fixAccess))
            menu.addItem(.separator())
        }
        let warnings = checks.filter { $0.level == .warning }
        if !warnings.isEmpty {
            for warning in warnings { add(to: menu, "⚠️ " + warning.title, #selector(showSetup)) }
            menu.addItem(.separator())
        }
        for (i, hotkey) in config.hotkeys.enumerated() {
            if hotkey.command == .app, i > 0, config.hotkeys[i - 1].command != .app { menu.addItem(.separator()) }
            // Shown as text: a real key equivalent could fire twice.
            let item = add(to: menu, hotkey.label, #selector(chooseHotkey))
            item.tag = i
            item.badge = NSMenuItemBadge(string: hotkey.keys)
        }
        if !unavailable.isEmpty {
            menu.addItem(.separator())
            menu.addItem(withTitle: "Could not register: " + unavailable.joined(separator: ", "), action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        add(to: menu, "Check Setup…", #selector(showSetup))
        add(to: menu, "Edit Config…", #selector(editConfig))
        add(to: menu, "Start at Login", #selector(toggleLogin)).state = LoginItem.isOn ? .on : .off
        menu.addItem(withTitle: "Quit Bloodsmith", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ selector: Selector) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
        item.target = self
        return item
    }
}
