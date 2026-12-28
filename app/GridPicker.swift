import AppKit

/// Shows each display's grid. Press the keys of two cells (or drag) to put the
/// window over everything between them. Press one key twice for a single cell.
/// Tab changes display and Escape closes.
final class GridPicker {
    /// Four keyboard rows of ten keys, so a cell's key sits where the cell does.
    private static let keys: [[(code: UInt16, label: String)]] = [
        [(18, "1"), (19, "2"), (20, "3"), (21, "4"), (23, "5"), (22, "6"), (26, "7"), (28, "8"), (25, "9"), (29, "0")],
        [(12, "Q"), (13, "W"), (14, "E"), (15, "R"), (17, "T"), (16, "Y"), (32, "U"), (34, "I"), (31, "O"), (35, "P")],
        [(0, "A"), (1, "S"), (2, "D"), (3, "F"), (5, "G"), (4, "H"), (38, "J"), (40, "K"), (37, "L"), (41, ";")],
        [(6, "Z"), (7, "X"), (8, "C"), (9, "V"), (11, "B"), (45, "N"), (46, "M"), (43, ","), (47, "."), (44, "/")],
    ]

    private var panels: [GridPanel] = []
    private var active = 0
    private var onPick: ((CGRect) -> Void)?
    private var observers: [NSObjectProtocol] = []

    var isOpen: Bool { !panels.isEmpty }

    static func label(_ cell: Int, in grid: Grid) -> String { keys[cell / grid.cols][cell % grid.cols].label }

    static func cell(forKey code: UInt16, in grid: Grid) -> Int? {
        for (row, line) in keys.enumerated() where row < grid.rows {
            if let col = line.firstIndex(where: { $0.code == code }), col < grid.cols { return row * grid.cols + col }
        }
        return nil
    }

    /// `window` is the current frame. `onPick` gets the new one.
    func open(window: CGRect, config: Config, onPick: @escaping (CGRect) -> Void) {
        close()
        let displays = Display.all()
        guard !displays.isEmpty else { return }
        self.onPick = onPick
        active = Core.display(for: window, in: displays.map(\.area))
        panels = displays.enumerated().map { index, display in
            let view = GridView(display: display, grid: config.grid(for: display.screen.localizedName), config: config)
            view.onKey = { [weak self] in self?.key($0) }
            view.onStart = { [weak self] in self?.activate(index) }
            view.onPick = { [weak self] in self?.pick($0) }
            return GridPanel(view: view, frame: display.screen.visibleFrame)
        }
        panels.forEach { $0.orderFrontRegardless() }
        activate(active)

        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: NSWindow.didResignKeyNotification, object: nil, queue: .main) { [weak self] _ in
            // Moving between our own panels is fine; anything else closes.
            DispatchQueue.main.async {
                guard let self, !self.panels.contains(where: \.isKeyWindow) else { return }
                self.close()
            }
        })
        observers.append(center.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.close()
        })
    }

    func close() {
        observers.forEach(NotificationCenter.default.removeObserver)
        observers = []
        let old = panels
        panels = []
        onPick = nil
        old.forEach { $0.orderOut(nil) }
    }

    private func activate(_ index: Int) {
        guard panels.indices.contains(index) else { return }
        active = index
        for (i, panel) in panels.enumerated() {
            panel.grid.isActive = i == index
            if i != index { panel.grid.first = nil }
        }
        panels[index].makeKeyAndOrderFront(nil)
    }

    private func key(_ event: NSEvent) {
        guard isOpen, !event.isARepeat else { return }
        let view = panels[active].grid
        switch event.keyCode {
        case 53: close()
        case 48:
            let step = event.modifierFlags.contains(.shift) ? panels.count - 1 : 1
            activate((active + step) % panels.count)
        default:
            guard let cell = Self.cell(forKey: event.keyCode, in: view.grid) else { return }
            if let first = view.first { view.choose(first, cell) } else { view.first = cell }
        }
    }

    private func pick(_ frame: CGRect) {
        let done = onPick
        close()
        done?(frame)
    }
}

/// Takes the keyboard without making Bloodsmith the active app.
private final class GridPanel: NSPanel {
    let grid: GridView

    init(view: GridView, frame: CGRect) {
        grid = view
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        setFrame(frame, display: false)
        contentView = view
        initialFirstResponder = view
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .popUpMenu
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        isReleasedWhenClosed = false
        hidesOnDeactivate = false
    }

    override var canBecomeKey: Bool { true }
}

private final class GridView: NSView {
    let grid: Grid
    private let display: Display
    private let config: Config
    /// Each cell in this view's coordinates, with the config's margin and gap.
    private let frames: [CGRect]
    private var last: Int? { didSet { needsDisplay = true } }

    var first: Int? { didSet { last = first; needsDisplay = true } }
    var isActive = false { didSet { needsDisplay = true } }
    var onKey: ((NSEvent) -> Void)?
    var onStart: (() -> Void)?
    var onPick: ((CGRect) -> Void)?

    init(display: Display, grid: Grid, config: Config) {
        self.display = display
        self.grid = grid
        self.config = config
        frames = (0..<grid.cols * grid.rows).map { cell in
            Core.cells(grid, cell, cell)
                .flatMap { Core.place($0, on: display.area, margin: config.margin, gap: config.gap) }?
                .offsetBy(dx: -display.area.minX, dy: -display.area.minY) ?? .zero
        }
        super.init(frame: CGRect(origin: .zero, size: display.area.size))
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func keyDown(with event: NSEvent) { onKey?(event) }

    func choose(_ a: Int, _ b: Int) {
        guard let region = Core.cells(grid, a, b),
              let frame = Core.place(region, on: display.area, margin: config.margin, gap: config.gap) else { return NSSound.beep() }
        onPick?(frame)
    }

    private func cell(at event: NSEvent) -> Int? {
        let p = convert(event.locationInWindow, from: nil)
        guard bounds.contains(p) else { return nil }
        let col = min(Int(p.x / bounds.width * CGFloat(grid.cols)), grid.cols - 1)
        let row = min(Int(p.y / bounds.height * CGFloat(grid.rows)), grid.rows - 1)
        return row * grid.cols + col
    }

    override func mouseDown(with event: NSEvent) {
        onStart?()
        first = cell(at: event)
    }

    override func mouseDragged(with event: NSEvent) {
        if first != nil, let cell = cell(at: event) { last = cell }
    }

    override func mouseUp(with event: NSEvent) {
        if let first, let last { choose(first, last) }
    }

    override func draw(_ dirtyRect: NSRect) {
        // Dracula, like the Hammerspoon cheat sheet.
        let background = NSColor(srgbRed: 0.157, green: 0.165, blue: 0.212, alpha: 1)
        let purple = NSColor(srgbRed: 0.741, green: 0.576, blue: 0.976, alpha: 1)
        let pink = NSColor(srgbRed: 1, green: 0.475, blue: 0.776, alpha: 1)
        let chosen = first.flatMap { a in Core.cells(grid, a, last ?? a) }

        for (cell, frame) in frames.enumerated() where frame != .zero {
            let middle = CGPoint(x: (CGFloat(cell % grid.cols) + 0.5) / CGFloat(grid.cols),
                                 y: (CGFloat(cell / grid.cols) + 0.5) / CGFloat(grid.rows))
            let isChosen = chosen?.contains(middle) ?? false
            let path = NSBezierPath(roundedRect: frame.insetBy(dx: 3, dy: 3), xRadius: 10, yRadius: 10)
            (isChosen ? pink.withAlphaComponent(0.55) : background.withAlphaComponent(isActive ? 0.72 : 0.4)).setFill()
            path.fill()
            (isActive ? purple : purple.withAlphaComponent(0.35)).setStroke()
            path.lineWidth = 2
            path.stroke()

            let text = NSAttributedString(string: GridPicker.label(cell, in: grid), attributes: [
                .font: NSFont.monospacedSystemFont(ofSize: min(frame.width, frame.height) * 0.3, weight: .bold),
                .foregroundColor: NSColor.white.withAlphaComponent(isActive ? 0.95 : 0.4),
            ])
            let size = text.size()
            text.draw(at: CGPoint(x: frame.midX - size.width / 2, y: frame.midY - size.height / 2))
        }
    }
}
