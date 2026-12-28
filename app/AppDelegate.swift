import AppKit
import ApplicationServices

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let mover = WindowMover()
    private let hotKeys = HotKeys()
    private let picker = GridPicker()
    private let toast = Toast()
    private let sheet = CheatSheet()
    private let hints = WindowHints()
    private let window = SettingsWindow()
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
        // Only seen with a Dock icon, when Bloodsmith is the active app. The
        // shortcuts in it always work in the settings window.
        let appMenu = NSMenu()
        appMenu.delegate = self
        window.onFix = { [weak self] in self?.fixAccess() }
        window.onEditConfig = { [weak self] in self?.editConfig() }
        window.onChange = { [weak self] in self?.apply($0) }
        let bar = NSMenu()
        bar.addItem(withTitle: "Bloodsmith", action: nil, keyEquivalent: "").submenu = appMenu
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        bar.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = bar

        reload()
        watcher = ConfigWatcher { [weak self] in self?.reloadAndTell() }
        // macOS does not announce access changes, so look every two seconds.
        setupTimer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in self?.refreshSetup() }
        setupTimer?.tolerance = 1

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
        ) { [weak self] _ in self?.refreshSetup() }
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            if let app { self?.mover.forget(pid: app.processIdentifier) }
        }
    }

    /// Opening the app again shows the window, since a menu bar manager may be
    /// hiding the icon.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            refreshSetup()
            show(checks.contains { $0.level == .problem } ? .setup : .settings)
        }
        return false
    }

    /// macOS adds its own Quit below these.
    func applicationDockMenu(_ sender: NSApplication) -> NSMenu? {
        let menu = NSMenu()
        fill(menu)
        return menu
    }

    private func placeIcon() {
        statusItem.isVisible = config.show_in.inMenuBar
        let policy: NSApplication.ActivationPolicy = config.show_in.inDock ? .regular : .accessory
        guard NSApp.activationPolicy() != policy else { return }
        NSApp.setActivationPolicy(policy)
        // Leaving the Dock hides the app's windows.
        if window.isOpen { DispatchQueue.main.async { [weak self] in self?.window.bringForward() } }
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

        placeIcon()
        toast.theme = Theme.of(config)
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
        window.update(checks: now, values: SettingsValues(config, isLocked: problem != nil), theme: Theme.of(config))
        guard now != checks else { return }
        checks = now
        let broken = now.first { $0.level == .problem }
        let label = broken.map { "Bloodsmith: \($0.title)" } ?? "Bloodsmith"
        statusItem.button?.image = broken == nil ? MenuBarIcon.drop
            : NSImage(systemSymbolName: "exclamationmark.triangle.fill", accessibilityDescription: label)
        statusItem.button?.setAccessibilityLabel(label)
        statusItem.button?.toolTip = label
        NSApp.dockTile.badgeLabel = broken == nil ? nil : "!"
    }

    @objc private func showSetup() { show(.setup) }
    @objc private func showSettings() { show(.settings) }
    @objc private func showAbout() { show(.about) }

    private func show(_ tab: SettingsWindow.Tab) {
        refreshSetup()
        window.show(tab)
    }

    private func apply(_ change: SettingsChange) {
        do {
            if case .startAtLogin(let on) = change { try LoginItem.set(on) }
            let edits = change.edits
            if !edits.isEmpty {
                try Config.change(edits)
                watcher?.skip()
                reload()
            }
        } catch {
            toast.show("Not changed: \(error is ConfigError ? "\(error)" : error.localizedDescription)", symbol: "exclamationmark.triangle.fill", seconds: 5)
        }
        refreshSetup()
        // Also puts a refused value back to what it was.
        window.reset()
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
            try Config.makeUserFile()
            try Process.run(URL(fileURLWithPath: "/usr/bin/open"), arguments: ["-t", file.path])
        } catch {
            toast.show(error.localizedDescription, symbol: "exclamationmark.triangle.fill", seconds: 6)
        }
    }

    @objc private func toggleLogin() {
        do {
            try LoginItem.set(!LoginItem.isOn)
            toast.show("Start at login: \(LoginItem.state)", symbol: "power", seconds: 2)
        } catch {
            toast.show(error.localizedDescription, symbol: "exclamationmark.triangle.fill", seconds: 6)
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
            if !sheetWasOpen { sheet.open(config) }
            return
        }
        if hotkey.command == .reload { return reloadAndTell() }
        if hotkey.command == .app { return toggle(hotkey.title) }
        if hotkey.command == .shell { return runShell(hotkey) }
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
            if !hints.open(for: app, theme: Theme.of(config)) {
                toast.show("\(app.localizedName ?? "This app") has no windows here", symbol: "macwindow", seconds: 2)
            }
            return
        }
        if hotkey.command == .layout { return arrange(hotkey.title) }
        if hotkey.command == .copyLayout { return copyLayout() }
        guard let app = NSWorkspace.shared.frontmostApplication,
              let window = AXWindow.focused(pid: app.processIdentifier), let frame = window.frame else {
            return NSSound.beep()
        }
        switch hotkey.command {
        case .grid:
            picker.open(window: frame, config: config) { [weak self, config = config!] target in
                if self?.mover.fit(window, to: target, config: config) != true { NSSound.beep() }
            }
        case .focus:
            picker.close()
            if !FocusDirection.move(from: window, pid: app.processIdentifier, x: hotkey.part.x, y: hotkey.part.y) { NSSound.beep() }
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

    private func arrange(_ name: String) {
        picker.close()
        guard let layout = config.layouts.first(where: { $0.name == name }) else { return }
        let count = Layouts.apply(layout, with: mover, config: config)
        if count == 0 {
            toast.show("\(name): none of its apps have windows here", symbol: "macwindow", seconds: 3)
        } else {
            toast.show("\(name): \(count) window\(count == 1 ? "" : "s") in place", symbol: "checkmark.circle.fill")
        }
    }

    private func copyLayout() {
        picker.close()
        guard let text = Layouts.current(config) else {
            return toast.show("There are no windows here to copy", symbol: "macwindow", seconds: 2)
        }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
        toast.show("Layout copied. Paste it into the config and give it a name.", symbol: "doc.on.clipboard", seconds: 4)
    }

    private func runShell(_ hotkey: Config.Hotkey) {
        picker.close()
        ShellCommand.run(hotkey.run) { [weak self] worked, words in
            if !worked {
                self?.toast.show("\(hotkey.label): \(words)", symbol: "exclamationmark.triangle.fill", seconds: 4)
            } else if !words.isEmpty {
                self?.toast.show(words, symbol: "checkmark.circle.fill", seconds: 2)
            }
        }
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
        menu.removeAllItems()
        fill(menu)
        menu.addItem(withTitle: "Quit Bloodsmith", action: #selector(NSApplication.terminate(_:)), keyEquivalent: menu === statusItem.menu ? "" : "q")
    }

    private func fill(_ menu: NSMenu) {
        refreshSetup()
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
        for section in [Section.resize, .move, .apps, .commands] {
            let submenu = NSMenu(title: section.rawValue)
            addHotkeys(in: section, to: submenu)
            guard submenu.numberOfItems > 0 else { continue }
            menu.addItem(withTitle: section.rawValue, action: nil, keyEquivalent: "").submenu = submenu
        }
        menu.addItem(.separator())
        addHotkeys(in: .bloodsmith, to: menu)
        if !unavailable.isEmpty {
            menu.addItem(.separator())
            menu.addItem(withTitle: "Could not register: " + unavailable.joined(separator: ", "), action: nil, keyEquivalent: "")
        }
        menu.addItem(.separator())
        add(to: menu, "Settings…", #selector(showSettings)).keyEquivalent = menu === NSApp.mainMenu?.items.first?.submenu ? "," : ""
        add(to: menu, "Check Setup…", #selector(showSetup))
        add(to: menu, "Edit Config…", #selector(editConfig))
        add(to: menu, "About Bloodsmith", #selector(showAbout)).badge = NSMenuItemBadge(string: Setup.version)
        add(to: menu, "Start at Login", #selector(toggleLogin)).state = LoginItem.isOn ? .on : .off
    }

    private func addHotkeys(in section: Section, to menu: NSMenu) {
        for (i, hotkey) in config.hotkeys.enumerated() where hotkey.section == section {
            // Shown as text: a real key equivalent could fire twice.
            let item = add(to: menu, hotkey.label, #selector(chooseHotkey))
            item.tag = i
            item.badge = NSMenuItemBadge(string: hotkey.modifierText(hyper: config.hyper) + " " + hotkey.keySymbol)
        }
    }

    @discardableResult
    private func add(to menu: NSMenu, _ title: String, _ selector: Selector) -> NSMenuItem {
        let item = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
        item.target = self
        return item
    }
}
