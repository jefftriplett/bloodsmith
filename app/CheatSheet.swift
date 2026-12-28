import AppKit

/// Lists every shortcut in the config. The next key press or click closes it,
/// and that key does not reach the app underneath.
final class CheatSheet {
    private var panel: SheetPanel?
    private var observer: NSObjectProtocol?
    private var clicks: Any?

    var isOpen: Bool { panel != nil }

    func open(_ hotkeys: [Config.Hotkey]) {
        close()
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let view = SheetView(columns: Self.columns(hotkeys), limit: screen.visibleFrame.insetBy(dx: 24, dy: 24).size)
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
        new.orderFrontRegardless()
        new.makeKey()

        observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: new, queue: .main) { [weak self] _ in
            self?.close()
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
    private static func columns(_ hotkeys: [Config.Hotkey]) -> [[SheetView.Section]] {
        func section(_ title: String, _ commands: Set<Command>) -> SheetView.Section {
            .init(title: title, rows: hotkeys.filter { commands.contains($0.command) }.map { ($0.modifierSymbols, $0.keySymbol, $0.label) })
        }
        return [
            [section("Resize", [.region])],
            [section("Move", [.anchor, .nextDisplay, .previousDisplay, .undo, .restore, .grid])],
            [section("Apps", [.app]), section("Bloodsmith", [.reload, .cheatSheet])],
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

    private static let background = NSColor(srgbRed: 0.157, green: 0.165, blue: 0.212, alpha: 1)
    private static let line = NSColor(srgbRed: 0.267, green: 0.278, blue: 0.353, alpha: 1)
    private static let foreground = NSColor(srgbRed: 0.973, green: 0.973, blue: 0.949, alpha: 1)
    private static let quiet = NSColor(srgbRed: 0.62, green: 0.67, blue: 0.82, alpha: 1)
    private static let cyan = NSColor(srgbRed: 0.545, green: 0.914, blue: 0.992, alpha: 1)
    private static let pink = NSColor(srgbRed: 1, green: 0.475, blue: 0.776, alpha: 1)
    private static let purple = NSColor(srgbRed: 0.741, green: 0.576, blue: 0.976, alpha: 1)

    private let pad: CGFloat = 32, titleHeight: CGFloat = 52, sectionHeight: CGFloat = 34, rowHeight: CGFloat = 34
    private let sectionGap: CGFloat = 16, columnGap: CGFloat = 40, capGap: CGFloat = 14, capPad: CGFloat = 10, footerHeight: CGFloat = 36

    private let columns: [[Section]]
    private let capWidth: CGFloat
    private let columnWidths: [CGFloat]
    private let full: CGSize
    private let scale: CGFloat
    var onClose: (() -> Void)?

    init(columns: [[Section]], limit: CGSize) {
        self.columns = columns
        let rows = columns.flatMap { $0 }.flatMap(\.rows)
        let cap = ceil(rows.map { Self.cap($0.mods, $0.key).size().width }.max() ?? 0) + capPad * 2
        capWidth = cap
        let gap = capGap
        columnWidths = columns.map { sections in
            cap + gap + ceil(sections.flatMap(\.rows).map { Self.label($0.label).size().width }.max() ?? 0)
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
        setAccessibilityValue(rows.map { "\($0.label): \($0.mods)\($0.key)" }.joined(separator: "\n"))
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

    private static func cap(_ mods: String, _ key: String) -> NSAttributedString {
        let out = NSMutableAttributedString(attributedString: text(mods + " ", .monospacedSystemFont(ofSize: 16, weight: .regular), foreground))
        out.append(text(key, .monospacedSystemFont(ofSize: 16, weight: .bold), pink))
        return out
    }

    private static func label(_ s: String) -> NSAttributedString { text(s, .systemFont(ofSize: 16), foreground) }

    override func draw(_ dirtyRect: NSRect) {
        let zoom = NSAffineTransform()
        zoom.scale(by: scale)
        zoom.concat()

        let back = NSBezierPath(roundedRect: CGRect(origin: .zero, size: full).insetBy(dx: 0.5, dy: 0.5), xRadius: 16, yRadius: 16)
        Self.background.setFill()
        back.fill()
        Self.line.setStroke()
        back.stroke()

        Self.text("Shortcuts", .systemFont(ofSize: 26, weight: .semibold), Self.purple).draw(at: CGPoint(x: pad, y: pad - 6))
        let footer = Self.text("Press any key to close", .systemFont(ofSize: 13), Self.quiet)
        footer.draw(at: CGPoint(x: (full.width - footer.size().width) / 2, y: full.height - pad - footer.size().height + 6))

        var x = pad
        for (sections, width) in zip(columns, columnWidths) {
            var y = pad + titleHeight
            for section in sections {
                Self.text(section.title.uppercased(), .systemFont(ofSize: 12, weight: .semibold), Self.cyan, kern: 1.4)
                    .draw(at: CGPoint(x: x, y: y + 8))
                y += sectionHeight
                for row in section.rows {
                    let box = CGRect(x: x, y: y + 3, width: capWidth, height: rowHeight - 6)
                    Self.line.setFill()
                    NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
                    let cap = Self.cap(row.mods, row.key), label = Self.label(row.label)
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
