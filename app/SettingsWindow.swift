import AppKit

/// Bloodsmith's one window, in the theme's colors: basic settings, the displays
/// with their grids, the setup checks, and what this app is. It stays open and follows changes made anywhere, such as turning on
/// Accessibility access or saving the config in an editor.
final class SettingsWindow {
    enum Tab: String, CaseIterable {
        case settings = "Settings", displays = "Displays", setup = "Setup", about = "About"
    }

    private struct State: Equatable {
        var tab: Tab
        var checks: [SetupCheck]
        var values: SettingsValues
        var needsAccess: Bool
        var showsEdges: Bool
    }

    private let width: CGFloat = 420
    private var panel: SettingsPanel?
    private var tab = Tab.settings
    private var checks: [SetupCheck] = []
    private var values: SettingsValues?
    private var theme = Theme.named("blood")
    private var showsEdges = false
    private var drawn: State?
    private var drawnTheme: Theme?

    var onFix: (() -> Void)?
    var onEditConfig: (() -> Void)?
    var onChange: ((SettingsChange) -> Void)?

    var isOpen: Bool { panel != nil }

    /// Cheap when nothing changed, so it can be called often.
    func update(checks: [SetupCheck], values: SettingsValues, theme: Theme) {
        self.checks = checks
        self.values = values
        self.theme = theme
        // Not under the user's fingers: a field being typed in would lose its text.
        if isOpen, !isTyping { draw() }
    }

    /// Draw again even if nothing changed, dropping what was typed.
    func reset() {
        guard isOpen else { return }
        drawn = nil
        draw()
    }

    func show(_ tab: Tab) {
        let isNew = panel == nil
        self.tab = tab
        if panel == nil {
            showsEdges = false
            drawn = nil
            let new = SettingsPanel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
            new.title = "Bloodsmith"
            new.isOpaque = false
            new.backgroundColor = .clear
            new.hasShadow = true
            new.level = .floating
            new.isMovableByWindowBackground = true
            new.isReleasedWhenClosed = false
            new.hidesOnDeactivate = false
            new.onDismiss = { [weak self] in self?.close() }
            new.onDefault = { [weak self] in
                guard let self else { return }
                self.tab == .setup && !AXIsProcessTrusted() ? self.fix() : self.close()
            }
            panel = new
            draw()
            if let area = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame {
                new.setFrameOrigin(CGPoint(x: (area.midX - new.frame.width / 2).rounded(), y: (area.midY - new.frame.height / 2).rounded()))
            }
        } else {
            draw()
        }
        bringForward()
        // macOS picks the first field, where stray typing would change a margin.
        if isNew { panel?.makeFirstResponder(nil) }
    }

    func bringForward() {
        NSApp.activate()
        panel?.makeKeyAndOrderFront(nil)
        panel?.orderFrontRegardless()
    }

    func close() {
        let old = panel
        panel = nil
        old?.orderOut(nil)
    }

    /// A number was typed and not saved yet.
    private var isTyping: Bool {
        ((panel?.firstResponder as? NSTextView)?.delegate as? NumberField)?.isEdited == true
    }

    /// Stop floating, so the prompt from macOS is not covered.
    private func fix() {
        panel?.level = .normal
        onFix?()
    }

    /// Controls call this from inside their own event handling, so wait for that
    /// to finish before the window is drawn again.
    private func send(_ change: SettingsChange) {
        DispatchQueue.main.async { [weak self] in self?.onChange?(change) }
    }

    private func draw() {
        guard let panel, let values else { return }
        let state = State(tab: tab, checks: checks, values: values, needsAccess: !AXIsProcessTrusted(), showsEdges: showsEdges || !values.margin.isEven)
        guard state != drawn || theme != drawnTheme else { return }
        drawn = state
        drawnTheme = theme

        let focus = focusedID
        let view = content(state)
        let size = view.fittingSize, old = panel.frame
        panel.appearance = NSAppearance(named: theme.isDark ? .darkAqua : .aqua)
        panel.contentView = view
        // Keep the top edge where it is when the height changes.
        panel.setFrame(CGRect(x: old.midX - size.width / 2, y: old.maxY - size.height, width: size.width, height: size.height), display: true)
        panel.invalidateShadow()
        panel.recalculateKeyViewLoop()
        if let focus, let control = view.descendant(focus) { panel.makeFirstResponder(control) }
    }

    /// The control with the keyboard, also when its text is being edited.
    private var focusedID: NSUserInterfaceItemIdentifier? {
        let responder = panel?.firstResponder
        if let editor = responder as? NSTextView, editor.isFieldEditor { return (editor.delegate as? NSView)?.identifier }
        return (responder as? NSControl)?.identifier
    }

    // MARK: Content

    private func content(_ state: State) -> NSView {
        let tabs = NSStackView(views: Tab.allCases.map { tab in
            let isBroken = tab == .setup && state.checks.contains { $0.level == .problem }
            let button = ThemedButton(tab.rawValue + (isBroken ? " !" : ""), theme: theme, isMain: tab == state.tab) { [weak self] in
                self?.panel?.makeFirstResponder(nil)
                self?.tab = tab
                self?.draw()
            }
            button.identifier = .init("tab-\(tab.rawValue)")
            button.setAccessibilityRole(.radioButton)
            button.setAccessibilityValue(tab == state.tab ? 1 : 0)
            return button
        })
        tabs.spacing = 8

        let body = switch state.tab {
        case .settings: settings(state)
        case .displays: displays(state)
        case .setup: setup(state)
        case .about: about()
        }
        let stack = NSStackView(views: [tabs] + body)
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.setCustomSpacing(22, after: tabs)
        if body.count > 1 { stack.setCustomSpacing(24, after: body[body.count - 2]) }
        stack.translatesAutoresizingMaskIntoConstraints = false

        let back = NSView()
        back.wantsLayer = true
        back.layer?.backgroundColor = theme.background.cgColor
        back.layer?.borderColor = theme.line.cgColor
        back.layer?.borderWidth = 1
        back.layer?.cornerRadius = 16
        back.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: back.topAnchor, constant: 24), stack.bottomAnchor.constraint(equalTo: back.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: back.leadingAnchor, constant: 28), stack.trailingAnchor.constraint(equalTo: back.trailingAnchor, constant: -28),
            stack.widthAnchor.constraint(equalToConstant: width),
        ])
        return back
    }

    private func label(_ text: String, _ font: NSFont, _ color: NSColor, width: CGFloat) -> NSTextField {
        let field = NSTextField(wrappingLabelWithString: text)
        field.font = font
        field.textColor = color
        field.isSelectable = false
        field.preferredMaxLayoutWidth = width
        return field
    }

    private func buttons(_ views: [NSView]) -> NSView {
        let row = NSStackView(views: [NSView()] + views)
        row.spacing = 10
        row.widthAnchor.constraint(equalToConstant: width).isActive = true
        return row
    }

    private func editButton() -> NSView {
        ThemedButton("Edit Config…", theme: theme, isMain: false) { [weak self] in
            self?.panel?.level = .normal
            self?.onEditConfig?()
        }
    }

    // MARK: Settings

    private func settings(_ state: State) -> [NSView] {
        let values = state.values
        var rows: [NSView] = []

        /// A name and note on the left, the control on the right.
        func add(_ name: String, note: String = "", _ control: NSView) {
            let text = NSStackView(views: [label(name, .systemFont(ofSize: 15, weight: .medium), theme.text, width: 210)])
            text.orientation = .vertical
            text.alignment = .leading
            text.spacing = 2
            if !note.isEmpty { text.addArrangedSubview(label(note, .systemFont(ofSize: 12), theme.quiet, width: 210)) }
            let row = NSStackView(views: [text, NSView(), control])
            row.spacing = 8
            row.widthAnchor.constraint(equalToConstant: width).isActive = true
            rows.append(row)
        }

        if values.isLocked {
            rows.append(label("The config has a mistake, so these cannot be changed until it is fixed. See Setup.", .systemFont(ofSize: 13), theme.warn, width: width))
        }

        let login = Switch(isOn: values.startsAtLogin, theme: theme) { [weak self] in self?.send(.startAtLogin($0)) }
        login.name("Start at login")
        add("Start at login", note: values.loginNote, login)

        let places: [(IconPlace, String)] = [(.menuBar, "Menu bar"), (.dock, "Dock"), (.both, "Menu bar and Dock"), (.none, "Nowhere")]
        add("Show icon in", note: values.place == .none ? "Open Bloodsmith again to see this window." : "",
            choice("Show icon in", places.map(\.1), at: places.firstIndex { $0.0 == values.place }, locked: values.isLocked) { [weak self] in self?.send(.place(places[$0].0)) })

        let themes = SettingsValues.themes
        if let current = themes.firstIndex(where: { $0.0 == values.theme }) {
            add("Theme", choice("Theme", themes.map(\.1), at: current, locked: values.isLocked) { [weak self] in self?.send(.theme(themes[$0].0)) })
        } else {
            add("Theme", note: "Your own theme, set in the config.", label(values.theme, .systemFont(ofSize: 14), theme.quiet, width: 180))
        }

        let margin = values.margin
        if state.showsEdges {
            let edges: [(String, WritableKeyPath<Margin, Double>)] = [("Top", \.top), ("Right", \.right), ("Bottom", \.bottom), ("Left", \.left)]
            for (name, edge) in edges {
                add("\(name) margin", number("\(name) margin", margin[keyPath: edge], locked: values.isLocked) { [weak self] in
                    // From the newest values: another edge may just have changed.
                    var new = self?.values?.margin ?? margin
                    new[keyPath: edge] = $0
                    self?.send(.margin(new))
                })
            }
        } else {
            let each = ThemedButton("Each edge…", theme: theme, isMain: false) { [weak self] in
                self?.showsEdges = true
                self?.draw()
            }
            each.isEnabled = !values.isLocked
            let both = NSStackView(views: [each, number("Margin", margin.top, locked: values.isLocked) { [weak self] in
                self?.send(.margin(Margin(top: $0, right: $0, bottom: $0, left: $0)))
            }])
            both.spacing = 8
            add("Margin", note: "Free space at display edges", both)
        }
        add("Gap", note: "Free space between windows", number("Gap", values.gap, locked: values.isLocked) { [weak self] in self?.send(.gap($0)) })

        let columns = choice("Grid columns", (1...10).map(String.init), at: values.grid.cols - 1, locked: values.isLocked) { [weak self] in
            self?.send(.grid(Grid(cols: $0 + 1, rows: self?.values?.grid.rows ?? values.grid.rows)))
        }
        let lines = choice("Grid rows", (1...4).map(String.init), at: values.grid.rows - 1, locked: values.isLocked) { [weak self] in
            self?.send(.grid(Grid(cols: self?.values?.grid.cols ?? values.grid.cols, rows: $0 + 1)))
        }
        let grid = NSStackView(views: [columns, label("x", .systemFont(ofSize: 14), theme.quiet, width: 20), lines])
        grid.spacing = 6
        add("Grid", note: values.hasOtherGrids ? "Columns x rows. The config sets other sizes for some displays." : "Columns x rows", grid)

        rows.append(buttons([
            editButton(),
            ThemedButton("Done", theme: theme, isMain: true) { [weak self] in
                self?.panel?.makeFirstResponder(nil)
                self?.close()
            },
        ]))
        return rows
    }

    private func choice(_ name: String, _ titles: [String], at index: Int?, locked: Bool, run: @escaping (Int) -> Void) -> NSView {
        let menu = Choice(titles, at: index ?? 0, run: run)
        menu.isEnabled = !locked
        menu.name(name)
        return menu
    }

    /// Points, from 0 to 500 as in the config.
    private func number(_ name: String, _ value: Double, locked: Bool, run: @escaping (Double) -> Void) -> NSView {
        let field = NumberField(value, run: run)
        field.isEnabled = !locked
        field.name(name)
        let row = NSStackView(views: [field, label("pt", .systemFont(ofSize: 13), theme.quiet, width: 20)])
        row.spacing = 5
        return row
    }

    // MARK: Displays

    private func displays(_ state: State) -> [NSView] {
        let displays = state.values.displays
        let rows = displays.enumerated().map { i, display -> NSView in
            let number = label("\(i + 1)", .monospacedDigitSystemFont(ofSize: 15, weight: .bold), theme.title, width: 20)
            number.widthAnchor.constraint(equalToConstant: 18).isActive = true
            let size = "\(Int(display.frame.width.rounded())) x \(Int(display.frame.height.rounded()))"
            let text = NSStackView(views: [
                label(display.name, .systemFont(ofSize: 15, weight: .medium), theme.text, width: 200),
                label(size + (display.isMain ? ", main display" : ""), .systemFont(ofSize: 12), theme.quiet, width: 200),
            ])
            text.orientation = .vertical
            text.alignment = .leading
            text.spacing = 2
            let locked = state.values.isLocked, which = "display \(i + 1)"
            let columns = choice("Columns on \(which)", (1...10).map(String.init), at: display.grid.cols - 1, locked: locked) { [weak self] in
                self?.send(.displayGrid(display, Grid(cols: $0 + 1, rows: display.grid.rows)))
            }
            let lines = choice("Rows on \(which)", (1...4).map(String.init), at: display.grid.rows - 1, locked: locked) { [weak self] in
                self?.send(.displayGrid(display, Grid(cols: display.grid.cols, rows: $0 + 1)))
            }
            let picker = NSStackView(views: [columns, label("x", .systemFont(ofSize: 14), theme.quiet, width: 20), lines])
            picker.spacing = 6
            let scopes = display.scopes
            let scope = choice("Grid of \(which) is for", scopes.map(\.title), at: scopes.firstIndex { $0.scope == display.scope }, locked: locked) { [weak self] in
                self?.send(.displayScope(display, scopes[$0].scope))
            }
            scope.widthAnchor.constraint(equalToConstant: 170).isActive = true
            let grid = NSStackView(views: [picker, scope])
            grid.orientation = .vertical
            grid.alignment = .trailing
            grid.spacing = 5
            let row = NSStackView(views: [number, text, NSView(), grid])
            row.spacing = 8
            row.widthAnchor.constraint(equalToConstant: width).isActive = true
            return row
        }
        let map = DisplayMap(displays, theme: theme, width: width, maxHeight: 250)
        let note = label(state.values.isLocked ? "The config has a mistake, so these cannot be changed until it is fixed. See Setup."
            : "Columns x rows, and which displays they are for. Resolutions are the \"looks like\" size in System Settings.",
                         .systemFont(ofSize: 12), state.values.isLocked ? theme.warn : theme.quiet, width: width)
        return [map] + rows + [note, buttons([editButton(), ThemedButton("Done", theme: theme, isMain: true) { [weak self] in self?.close() }])]
    }

    // MARK: Setup

    private func setup(_ state: State) -> [NSView] {
        func symbol(_ name: String, _ size: CGFloat, _ color: NSColor, _ words: String) -> NSImageView {
            let view = NSImageView(image: NSImage(systemSymbolName: name, accessibilityDescription: words) ?? NSImage())
            view.symbolConfiguration = .init(pointSize: size, weight: .semibold)
            view.contentTintColor = color
            view.setContentHuggingPriority(.required, for: .horizontal)
            view.widthAnchor.constraint(equalToConstant: size + 10).isActive = true
            return view
        }
        let broken = state.checks.contains { $0.level == .problem }
        let header = label(broken ? "Bloodsmith needs attention" : "Bloodsmith is ready", .systemFont(ofSize: 22, weight: .semibold), theme.title, width: width)
        let rows = state.checks.map { check -> NSView in
            let (name, color, words) = switch check.level {
            case .ok: ("checkmark.circle.fill", theme.good, "OK")
            case .note: ("info.circle.fill", theme.quiet, "Note")
            case .warning: ("exclamationmark.triangle.fill", theme.warn, "Warning")
            case .problem: ("xmark.circle.fill", theme.bad, "Problem")
            }
            let text = NSStackView(views: [label(check.title, .systemFont(ofSize: 15, weight: .medium), theme.text, width: width - 50)])
            text.orientation = .vertical
            text.alignment = .leading
            text.spacing = 3
            if !check.detail.isEmpty { text.addArrangedSubview(label(check.detail, .systemFont(ofSize: 13), theme.quiet, width: width - 50)) }
            let row = NSStackView(views: [symbol(name, 16, color, words), text])
            row.alignment = .top
            row.spacing = 10
            return row
        }
        let end = state.needsAccess
            ? [ThemedButton("Not Now", theme: theme, isMain: false) { [weak self] in self?.close() },
               ThemedButton("Fix Accessibility Access", theme: theme, isMain: true) { [weak self] in self?.fix() }]
            : [ThemedButton("Done", theme: theme, isMain: true) { [weak self] in self?.close() }]
        return [header] + rows + [buttons(end)]
    }
}

// MARK: About

private extension SettingsWindow {
    static let project = URL(string: "https://github.com/jefftriplett/bloodsmith")!
    static let author = URL(string: "https://github.com/jefftriplett")!

    func about() -> [NSView] {
        // From the bundle: macOS may still have an old icon cached.
        let icon = NSImageView(image: NSImage(named: "AppIcon") ?? NSApp.applicationIconImage)
        icon.imageScaling = .scaleProportionallyUpOrDown
        icon.setAccessibilityElement(false)
        icon.widthAnchor.constraint(equalToConstant: 112).isActive = true
        icon.heightAnchor.constraint(equalToConstant: 112).isActive = true
        let version = label("Version \(Setup.version)", .systemFont(ofSize: 13), theme.quiet, width: width)
        version.isSelectable = true
        let by = NSStackView(views: [label("by", .systemFont(ofSize: 14), theme.text, width: 30), link("Jeff Triplett", to: Self.author)])
        by.spacing = 4

        let page = NSStackView(views: [
            icon,
            label("Bloodsmith", .systemFont(ofSize: 26, weight: .semibold), theme.title, width: width),
            version,
            by,
            link("github.com/jefftriplett/bloodsmith", to: Self.project),
        ])
        page.orientation = .vertical
        page.alignment = .centerX
        page.spacing = 6
        page.setCustomSpacing(14, after: version)
        page.widthAnchor.constraint(equalToConstant: width).isActive = true
        return [page, buttons([ThemedButton("Done", theme: theme, isMain: true) { [weak self] in self?.close() }])]
    }

    func link(_ title: String, to url: URL) -> NSView {
        LinkButton(title, color: theme.section) { [weak self] in
            // Stop floating, so the browser is not covered.
            self?.panel?.level = .normal
            NSWorkspace.shared.open(url)
        }
    }
}

private extension NSView {
    func descendant(_ id: NSUserInterfaceItemIdentifier) -> NSView? {
        if identifier == id { return self }
        for view in subviews { if let found = view.descendant(id) { return found } }
        return nil
    }

    /// For VoiceOver, and to give the keyboard back after drawing again.
    func name(_ name: String) {
        identifier = .init(name)
        setAccessibilityLabel(name)
    }
}

private final class SettingsPanel: NSPanel {
    var onDismiss: (() -> Void)?
    var onDefault: (() -> Void)?

    override var canBecomeKey: Bool { true }
    override func cancelOperation(_ sender: Any?) { onDismiss?() }
    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 36, 76: onDefault?()
        case 53: onDismiss?()
        case 13 where event.modifierFlags.contains(.command): onDismiss?()
        default: super.keyDown(with: event)
        }
    }
}

/// A switch in the theme's colors, which NSSwitch cannot have.
private final class Switch: NSButton {
    private let run: (Bool) -> Void
    private let theme: Theme

    init(isOn: Bool, theme: Theme, run: @escaping (Bool) -> Void) {
        self.run = run
        self.theme = theme
        super.init(frame: .zero)
        setButtonType(.pushOnPushOff)
        isBordered = false
        title = ""
        state = isOn ? .on : .off
        target = self
        action = #selector(flip)
        setAccessibilityRole(.checkBox)
        setAccessibilitySubrole(.switch)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var intrinsicContentSize: NSSize { NSSize(width: 42, height: 24) }
    override var focusRingMaskBounds: NSRect { bounds }
    override func drawFocusRingMask() { track.fill() }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    private var track: NSBezierPath { NSBezierPath(roundedRect: bounds, xRadius: bounds.height / 2, yRadius: bounds.height / 2) }

    override func draw(_ dirtyRect: NSRect) {
        let isOn = state == .on, size = bounds.height - 6
        (isOn ? theme.title : theme.line).setFill()
        track.fill()
        (isOn ? theme.onTitle : theme.quiet).setFill()
        NSBezierPath(ovalIn: NSRect(x: isOn ? bounds.maxX - size - 3 : 3, y: 3, width: size, height: size)).fill()
    }

    @objc private func flip() { run(state == .on) }
}

private final class Choice: NSPopUpButton {
    private let run: (Int) -> Void

    init(_ titles: [String], at index: Int, run: @escaping (Int) -> Void) {
        self.run = run
        super.init(frame: .zero, pullsDown: false)
        addItems(withTitles: titles)
        selectItem(at: index)
        target = self
        action = #selector(choose)
    }

    required init?(coder: NSCoder) { fatalError("not used") }
    @objc private func choose() { run(indexOfSelectedItem) }
}

/// Saves on Return, Tab or a click elsewhere. Anything but a number goes back
/// to what it was.
private final class NumberField: NSTextField, NSTextFieldDelegate {
    private let value: Double
    private let run: (Double) -> Void

    init(_ value: Double, run: @escaping (Double) -> Void) {
        self.value = value
        self.run = run
        super.init(frame: .zero)
        stringValue = SettingsChange.number(value)
        alignment = .right
        font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
        bezelStyle = .roundedBezel
        delegate = self
        widthAnchor.constraint(equalToConstant: 56).isActive = true
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    var isEdited: Bool { (currentEditor()?.string ?? stringValue) != SettingsChange.number(value) }

    func controlTextDidEndEditing(_ obj: Notification) {
        let typed = Double(stringValue.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "."))
        guard let typed, typed.isFinite else { return stringValue = SettingsChange.number(value) }
        let new = min(max(typed, 0), 500)
        stringValue = SettingsChange.number(new)
        if new != value { run(new) }
    }
}

private final class LinkButton: NSButton {
    private let run: () -> Void

    init(_ title: String, color: NSColor, run: @escaping () -> Void) {
        self.run = run
        super.init(frame: .zero)
        isBordered = false
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: color, .underlineStyle: NSUnderlineStyle.single.rawValue,
        ])
        target = self
        action = #selector(press)
        setAccessibilityRole(.link)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override func resetCursorRects() { addCursorRect(bounds, cursor: .pointingHand) }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc private func press() { run() }
}

private final class ThemedButton: NSButton {
    private let run: () -> Void
    private let fill: NSColor

    init(_ title: String, theme: Theme, isMain: Bool, run: @escaping () -> Void) {
        self.run = run
        fill = isMain ? theme.title : theme.line
        super.init(frame: .zero)
        isBordered = false
        wantsLayer = true
        layer?.cornerRadius = 8
        layer?.backgroundColor = fill.cgColor
        attributedTitle = NSAttributedString(string: title, attributes: [
            .font: NSFont.systemFont(ofSize: 14, weight: .semibold), .foregroundColor: isMain ? theme.onTitle : theme.text,
        ])
        target = self
        action = #selector(press)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var intrinsicContentSize: NSSize {
        let size = attributedTitle.size()
        return NSSize(width: ceil(size.width) + 32, height: 34)
    }

    override var isHighlighted: Bool {
        didSet { layer?.backgroundColor = (isHighlighted ? fill.blended(withFraction: 0.2, of: .black) ?? fill : fill).cgColor }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    @objc private func press() { run() }
}
