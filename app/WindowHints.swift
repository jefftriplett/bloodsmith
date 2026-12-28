import AppKit
import ApplicationServices

/// Puts a letter on each window of one app. Pressing the letter, or clicking
/// it, brings that window to the front. Escape or a click elsewhere closes.
final class WindowHints {
    /// The home row first. Codes are key positions, like the grid picker's.
    private static let keys: [(code: UInt16, label: String)] = [
        (0, "A"), (1, "S"), (2, "D"), (3, "F"), (5, "G"), (4, "H"), (38, "J"), (40, "K"), (37, "L"),
        (12, "Q"), (13, "W"), (14, "E"), (15, "R"), (17, "T"), (16, "Y"), (32, "U"), (34, "I"), (31, "O"), (35, "P"),
        (6, "Z"), (7, "X"), (8, "C"), (9, "V"), (11, "B"), (45, "N"), (46, "M"),
    ]

    private var panels: [HintPanel] = []
    private var windows: [AXWindow] = []
    private var app: NSRunningApplication?
    private var observer: NSObjectProtocol?
    private var clicks: Any?

    var isOpen: Bool { !panels.isEmpty }

    /// False when the app has no windows to show. They are lettered front to
    /// back, so A is the current window and S the one behind it.
    func open(for app: NSRunningApplication, theme: Theme) -> Bool {
        close()
        let displays = Display.all()
        guard let primary = displays.first?.screen else { return false }
        let found = AXWindow.all(pid: app.processIdentifier).compactMap { window in window.frame.map { (window, $0) } }.prefix(Self.keys.count)
        guard !found.isEmpty else { return false }
        self.app = app
        windows = found.map(\.0)

        var taken: [CGRect] = []
        panels = found.enumerated().map { index, item in
            let (window, frame) = item
            let view = HintView(key: Self.keys[index].label, title: window.title, isMinimized: window.isMinimized, theme: theme)
            view.onKey = { [weak self] in self?.key($0) }
            view.onClick = { [weak self] in self?.pick(index) }
            // Centered on the window, but always on a display and never over another hint.
            let area = displays[Core.display(for: frame, in: displays.map(\.area))].area
            let size = view.frame.size
            var spot = CGRect(x: min(max(frame.midX - size.width / 2, area.minX), area.maxX - size.width),
                              y: min(max(frame.midY - size.height / 2, area.minY), area.maxY - size.height), width: size.width, height: size.height)
            while let other = taken.first(where: { $0.intersects(spot) }), other.maxY + 8 + size.height <= area.maxY { spot.origin.y = other.maxY + 8 }
            taken.append(spot)
            spot.origin.y = primary.frame.maxY - spot.maxY
            return HintPanel(view: view, frame: spot)
        }
        // The last one ordered is on top, so go back to front.
        panels.reversed().forEach { $0.orderFrontRegardless() }
        panels[0].makeKey()
        let grace = FocusGrace()

        observer = NotificationCenter.default.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            // Moving between our own panels is fine; anything else closes.
            DispatchQueue.main.async {
                guard let self, !self.panels.contains(where: \.isKeyWindow), !grace.hold(self.panels.first) else { return }
                self.close()
            }
        }
        clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in self?.close() }
        return true
    }

    func close() {
        if let observer { NotificationCenter.default.removeObserver(observer) }
        if let clicks { NSEvent.removeMonitor(clicks) }
        observer = nil
        clicks = nil
        let old = panels
        panels = []
        windows = []
        app = nil
        old.forEach { $0.orderOut(nil) }
    }

    private func key(_ event: NSEvent) {
        guard !event.isARepeat else { return }
        if event.keyCode == 53 { return close() }
        if let index = Self.keys.firstIndex(where: { $0.code == event.keyCode }), index < windows.count { pick(index) }
    }

    private func pick(_ index: Int) {
        guard windows.indices.contains(index) else { return }
        let window = windows[index], owner = app
        close()
        if !window.focus() { NSSound.beep() }
        owner?.activate()
    }
}

/// Takes the keyboard without making Bloodsmith the active app.
private final class HintPanel: NSPanel {
    init(view: NSView, frame: CGRect) {
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        contentView = view
        initialFirstResponder = view
        isOpaque = false
        backgroundColor = .clear
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { true }
}

private final class HintView: NSView {
    private static let height: CGFloat = 60, capSize: CGFloat = 40, pad: CGFloat = 10
    private let key: NSAttributedString
    private let title: NSAttributedString
    private let theme: Theme
    var onKey: ((NSEvent) -> Void)?
    var onClick: (() -> Void)?

    init(key: String, title: String, isMinimized: Bool, theme: Theme) {
        self.theme = theme
        self.key = NSAttributedString(string: key, attributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 26, weight: .bold), .foregroundColor: theme.key,
        ])
        let cut = NSMutableParagraphStyle()
        cut.lineBreakMode = .byTruncatingTail
        let words = (title.isEmpty ? "Untitled" : title) + (isMinimized ? " (minimized)" : "")
        self.title = NSAttributedString(string: words, attributes: [
            .font: NSFont.systemFont(ofSize: 16, weight: .medium), .foregroundColor: theme.text, .paragraphStyle: cut,
        ])
        let width = Self.pad + Self.capSize + 12 + min(ceil(self.title.size().width) + 2, 320) + 18
        super.init(frame: CGRect(x: 0, y: 0, width: width, height: Self.height))
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("\(key): \(words)")
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func keyDown(with event: NSEvent) { onKey?(event) }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func accessibilityPerformPress() -> Bool {
        onClick?()
        return true
    }

    override func draw(_ dirtyRect: NSRect) {
        let back = NSBezierPath(roundedRect: bounds.insetBy(dx: 1, dy: 1), xRadius: 14, yRadius: 14)
        theme.background.withAlphaComponent(0.95).setFill()
        back.fill()
        theme.title.setStroke()
        back.lineWidth = 2
        back.stroke()

        let cap = CGRect(x: Self.pad, y: (bounds.height - Self.capSize) / 2, width: Self.capSize, height: Self.capSize)
        theme.line.setFill()
        NSBezierPath(roundedRect: cap, xRadius: 8, yRadius: 8).fill()
        key.draw(at: CGPoint(x: cap.midX - key.size().width / 2, y: cap.midY - key.size().height / 2))
        let height = title.size().height
        title.draw(in: CGRect(x: cap.maxX + 12, y: (bounds.height - height) / 2, width: bounds.width - cap.maxX - 12 - 16, height: height))
    }
}
