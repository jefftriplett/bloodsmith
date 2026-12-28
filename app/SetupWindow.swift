import AppKit

/// The setup checks in the theme's colors. It stays open and follows changes,
/// so turning on Accessibility access shows up while it is on screen.
final class SetupWindow {
    private var panel: SetupPanel?
    var onFix: (() -> Void)?

    var isOpen: Bool { panel != nil }

    func show(_ checks: [SetupCheck], theme: Theme) {
        let needsAccess = !AXIsProcessTrusted()
        let view = content(checks, needsAccess: needsAccess, theme: theme)
        let size = view.fittingSize
        if let panel {
            // Keep the top edge where it is when the number of lines changes.
            let old = panel.frame
            panel.contentView = view
            panel.setFrame(CGRect(x: old.midX - size.width / 2, y: old.maxY - size.height, width: size.width, height: size.height), display: true)
            panel.invalidateShadow()
            return
        }
        guard let area = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame else { return }
        let new = SetupPanel(contentRect: CGRect(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(),
                                                 width: size.width, height: size.height),
                             styleMask: [.borderless], backing: .buffered, defer: false)
        new.title = "Bloodsmith setup"
        new.contentView = view
        new.isOpaque = false
        new.backgroundColor = .clear
        new.hasShadow = true
        new.level = .floating
        new.isMovableByWindowBackground = true
        new.isReleasedWhenClosed = false
        new.hidesOnDeactivate = false
        new.onDismiss = { [weak self] in self?.close() }
        new.onDefault = { [weak self] in AXIsProcessTrusted() ? self?.close() : self?.fix() }
        panel = new
        bringForward()
    }

    func bringForward() {
        NSApp.activate()
        panel?.makeKeyAndOrderFront(nil)
        panel?.orderFrontRegardless()
    }

    func close() {
        panel?.orderOut(nil)
        panel = nil
    }

    /// Stop floating, so the prompt from macOS is not covered.
    private func fix() {
        panel?.level = .normal
        onFix?()
    }

    private func content(_ checks: [SetupCheck], needsAccess: Bool, theme: Theme) -> NSView {
        let width: CGFloat = 400
        func label(_ text: String, _ font: NSFont, _ color: NSColor, width: CGFloat) -> NSTextField {
            let field = NSTextField(wrappingLabelWithString: text)
            field.font = font
            field.textColor = color
            field.isSelectable = false
            field.preferredMaxLayoutWidth = width
            return field
        }
        func symbol(_ name: String, _ size: CGFloat, _ color: NSColor, _ words: String?) -> NSImageView {
            let view = NSImageView(image: NSImage(systemSymbolName: name, accessibilityDescription: words) ?? NSImage())
            view.symbolConfiguration = .init(pointSize: size, weight: .semibold)
            view.contentTintColor = color
            view.setContentHuggingPriority(.required, for: .horizontal)
            view.widthAnchor.constraint(equalToConstant: size + 10).isActive = true
            return view
        }

        let broken = checks.contains { $0.level == .problem }
        let header = NSStackView(views: [
            symbol("hammer.fill", 22, theme.title, nil),
            label(broken ? "Bloodsmith needs attention" : "Bloodsmith is ready", .systemFont(ofSize: 22, weight: .semibold), theme.title, width: width),
        ])
        header.spacing = 8

        let rows = checks.map { check -> NSView in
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

        let buttons = NSStackView()
        buttons.spacing = 10
        buttons.addArrangedSubview(NSView())
        if needsAccess {
            buttons.addArrangedSubview(ThemedButton("Not Now", theme: theme, isMain: false) { [weak self] in self?.close() })
            buttons.addArrangedSubview(ThemedButton("Fix Accessibility Access", theme: theme, isMain: true) { [weak self] in self?.fix() })
        } else {
            buttons.addArrangedSubview(ThemedButton("Done", theme: theme, isMain: true) { [weak self] in self?.close() })
        }

        let stack = NSStackView(views: [header] + rows + [buttons])
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 14
        stack.setCustomSpacing(20, after: header)
        if let last = rows.last { stack.setCustomSpacing(24, after: last) }
        stack.translatesAutoresizingMaskIntoConstraints = false

        let back = NSView()
        back.wantsLayer = true
        back.layer?.backgroundColor = theme.background.cgColor
        back.layer?.borderColor = theme.line.cgColor
        back.layer?.borderWidth = 1
        back.layer?.cornerRadius = 16
        back.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: back.topAnchor, constant: 28), stack.bottomAnchor.constraint(equalTo: back.bottomAnchor, constant: -24),
            stack.leadingAnchor.constraint(equalTo: back.leadingAnchor, constant: 28), stack.trailingAnchor.constraint(equalTo: back.trailingAnchor, constant: -28),
            stack.widthAnchor.constraint(equalToConstant: width), buttons.widthAnchor.constraint(equalToConstant: width),
        ])
        return back
    }
}

private final class SetupPanel: NSPanel {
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
