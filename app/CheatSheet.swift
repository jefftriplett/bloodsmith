import AppKit

/// Lists every shortcut in the config. The next key press or click closes it,
/// and that key does not reach the app underneath.
final class CheatSheet {
    private var panel: SheetPanel?
    private var observer: NSObjectProtocol?
    private var clicks: Any?

    var isOpen: Bool { panel != nil }

    func open(_ config: Config) {
        close()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let view = SheetView(columns: Self.columns(config), hyper: Config.symbols(config.hyper), theme: Theme.of(config), limit: screen.visibleFrame.insetBy(dx: 24, dy: 24).size)
        view.onClose = { [weak self] in self?.close() }
        let size = view.frame.size, area = screen.visibleFrame
        let new = SheetPanel(contentRect: CGRect(x: (area.midX - size.width / 2).rounded(), y: (area.midY - size.height / 2).rounded(),
                                                 width: size.width, height: size.height),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        new.contentView = view
        new.initialFirstResponder = view
        new.isOpaque = false
        new.backgroundColor = .clear
        new.level = .popUpMenu
        new.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        new.isReleasedWhenClosed = false
        new.hidesOnDeactivate = false
        panel = new
        let grace = FocusGrace()
        new.orderFrontRegardless()
        new.makeKey()

        observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: new, queue: .main) { [weak self] _ in
            // Not from inside the notification: the panel is still resigning.
            DispatchQueue.main.async {
                guard let self, self.panel === new, !new.isKeyWindow, !grace.hold(new) else { return }
                NSLog("Bloodsmith: the cheat sheet closed because it lost the keyboard")
                self.close()
            }
        }
        // Clicks in other apps. Ones on the sheet itself go to the view.
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.close() }
    }

    func close() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        if let clicks { NSEvent.removeMonitor(clicks) }
        observer = nil
        clicks = nil
        let old = panel
        panel = nil
        old?.orderOut(nil)
    }

    /// Config order is kept inside each section.
    private static func columns(_ config: Config) -> [[SheetView.Section]] {
        func section(_ title: String, _ commands: Set<Command>) -> SheetView.Section {
            .init(title: title, rows: config.hotkeys.filter { commands.contains($0.command) }.map { ($0.modifierText(hyper: config.hyper), $0.keySymbol, $0.label) })
        }
        return [
            [section("Resize", [.region])],
            [section("Move", [.anchor, .nextDisplay, .previousDisplay, .undo, .restore, .grid])],
            [section("Apps", [.hints, .app]), section("Commands", [.shell]), section("Bloodsmith", [.reload, .cheatSheet])],
        ].map { $0.filter { !$0.rows.isEmpty } }.filter { !$0.isEmpty }
    }
}

/// Takes the keyboard without making Bloodsmith the active app.
private final class SheetPanel: NSPanel {
    override var canBecomeKey: Bool { true }
}

private final class SheetView: NSView {
    struct Section {
        var title: String
        var rows: [(mods: String, key: String, label: String)]
    }

    private let theme: Theme
    /// What hyper stands for, or empty when it is not set.
    private let hyper: String

    private let pad: CGFloat = 32, titleHeight: CGFloat = 52, sectionHeight: CGFloat = 34, rowHeight: CGFloat = 34
    private let sectionGap: CGFloat = 16, columnGap: CGFloat = 40, capGap: CGFloat = 14, capPad: CGFloat = 10, footerHeight: CGFloat = 36

    private let columns: [[Section]]
    private let capWidth: CGFloat
    private let columnWidths: [CGFloat]
    private let full: CGSize
    private let scale: CGFloat
    var onClose: (() -> Void)?

    init(columns: [[Section]], hyper: String, theme: Theme, limit: CGSize) {
        self.theme = theme
        self.hyper = hyper
        self.columns = columns
        let rows = columns.flatMap { $0 }.flatMap(\.rows)
        let cap = ceil(rows.map { Self.cap($0.mods, $0.key, theme).size().width }.max() ?? 0) + capPad * 2
        capWidth = cap
        let gap = capGap
        columnWidths = columns.map { sections in
            cap + gap + ceil(sections.flatMap(\.rows).map { Self.label($0.label, theme).size().width }.max() ?? 0)
        }
        let sectionHeight = sectionHeight, rowHeight = rowHeight, sectionGap = sectionGap
        let heights = columns.map { sections in
            sections.reduce(0) { $0 + sectionHeight + CGFloat($1.rows.count) * rowHeight } + CGFloat(sections.count - 1) * sectionGap
        }
        let width = max(420, columnWidths.reduce(0, +) + columnGap * CGFloat(max(columns.count - 1, 0)) + pad * 2)
        full = CGSize(width: width, height: pad * 2 + titleHeight + (heights.max() ?? 0) + footerHeight)
        // Shrink to fit a small display, but never enlarge.
        scale = min(1, limit.width / full.width, limit.height / full.height)
        super.init(frame: CGRect(x: 0, y: 0, width: ceil(full.width * scale), height: ceil(full.height * scale)))
        setAccessibilityElement(true)
        setAccessibilityRole(.staticText)
        setAccessibilityLabel("Shortcuts")
        setAccessibilityValue((hyper.isEmpty ? "" : "hyper is \(hyper)\n") + rows.map { "\($0.label): \($0.mods)\($0.key)" }.joined(separator: "\n"))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { onClose?() }
    override func rightMouseDown(with event: NSEvent) { onClose?() }
    override func keyDown(with event: NSEvent) {
        // Still holding the shortcut that opened the sheet.
        if !event.isARepeat { onClose?() }
    }

    private static func text(_ s: String, _ font: NSFont, _ color: NSColor, kern: CGFloat = 0) -> NSAttributedString {
        NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: color, .kern: kern])
    }

    private static func cap(_ mods: String, _ key: String, _ theme: Theme) -> NSAttributedString {
        let out = NSMutableAttributedString(attributedString: text(mods + " ", .monospacedSystemFont(ofSize: 16, weight: .regular), theme.text))
        out.append(text(key, .monospacedSystemFont(ofSize: 16, weight: .bold), theme.key))
        return out
    }

    private static func label(_ s: String, _ theme: Theme) -> NSAttributedString { text(s, .systemFont(ofSize: 16), theme.text) }

    override func draw(_ dirtyRect: NSRect) {
        let zoom = NSAffineTransform()
        zoom.scale(by: scale)
        zoom.concat()

        let back = NSBezierPath(roundedRect: CGRect(origin: .zero, size: full).insetBy(dx: 0.5, dy: 0.5), xRadius: 16, yRadius: 16)
        theme.background.setFill()
        back.fill()
        theme.line.setStroke()
        back.stroke()

        Self.text("Shortcuts", .systemFont(ofSize: 26, weight: .semibold), theme.title).draw(at: CGPoint(x: pad, y: pad - 6))
        if !hyper.isEmpty {
            let font = NSFont.monospacedSystemFont(ofSize: 16, weight: .medium)
            let note = NSMutableAttributedString(attributedString: Self.text("hyper", font, theme.section))
            note.append(Self.text(" = \(hyper)", font, theme.text))
            note.draw(at: CGPoint(x: full.width - pad - note.size().width, y: pad + 3))
        }
        let footer = Self.text("Press any key to close", .systemFont(ofSize: 13), theme.quiet)
        footer.draw(at: CGPoint(x: (full.width - footer.size().width) / 2, y: full.height - pad - footer.size().height + 6))

        var x = pad
        for (sections, width) in zip(columns, columnWidths) {
            var y = pad + titleHeight
            for section in sections {
                Self.text(section.title.uppercased(), .systemFont(ofSize: 12, weight: .semibold), theme.section, kern: 1.4)
                    .draw(at: CGPoint(x: x, y: y + 8))
                y += sectionHeight
                for row in section.rows {
                    let box = CGRect(x: x, y: y + 3, width: capWidth, height: rowHeight - 6)
                    theme.line.setFill()
                    NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
                    let cap = Self.cap(row.mods, row.key, theme), label = Self.label(row.label, theme)
                    cap.draw(at: CGPoint(x: box.maxX - capPad - cap.size().width, y: box.midY - cap.size().height / 2))
                    label.draw(at: CGPoint(x: box.maxX + capGap, y: box.midY - label.size().height / 2))
                    y += rowHeight
                }
                y += sectionGap
            }
            x += width + columnGap
        }
    }
}
