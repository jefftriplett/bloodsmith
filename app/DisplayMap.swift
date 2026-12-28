import AppKit

/// One display as the Displays tab shows it.
struct DisplayInfo: Equatable {
    var name: String
    /// The whole display, in points from the main display's top-left corner.
    var frame: CGRect
    var isMain: Bool
    var grid: Grid
    /// Which rule in the config chose the grid.
    var reason: String

    /// Top row first, each from left to right, which is also how they are numbered.
    static func all(_ config: Config) -> [DisplayInfo] {
        guard let top = NSScreen.screens.first?.frame.maxY else { return [] }
        return Display.all().enumerated().map { i, display in
            let f = display.screen.frame, (grid, reason) = config.grid(for: display)
            return DisplayInfo(name: display.screen.localizedName, frame: CGRect(x: f.minX, y: top - f.maxY, width: f.width, height: f.height),
                               isMain: i == 0, grid: grid, reason: reason)
        }.sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
    }
}

/// The displays as they are arranged, to scale, each with its grid and number.
final class DisplayMap: NSView {
    private let displays: [DisplayInfo]
    private let theme: Theme
    private let size: CGSize
    private let scale: CGFloat
    private let bounding: CGRect

    init(_ displays: [DisplayInfo], theme: Theme, width: CGFloat, maxHeight: CGFloat) {
        self.displays = displays
        self.theme = theme
        bounding = displays.dropFirst().reduce(displays.first?.frame ?? CGRect(x: 0, y: 0, width: 1, height: 1)) { $0.union($1.frame) }
        scale = min(width / bounding.width, maxHeight / bounding.height)
        size = CGSize(width: width, height: ceil(bounding.height * scale))
        super.init(frame: .zero)
        setAccessibilityElement(true)
        setAccessibilityRole(.image)
        setAccessibilityLabel("Map of \(displays.count) \(displays.count == 1 ? "display" : "displays")")
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    override var isFlipped: Bool { true }
    override var intrinsicContentSize: NSSize { size }

    override func draw(_ dirtyRect: NSRect) {
        let left = (size.width - bounding.width * scale) / 2
        for (i, display) in displays.enumerated() {
            let f = display.frame
            let box = CGRect(x: left + (f.minX - bounding.minX) * scale, y: (f.minY - bounding.minY) * scale, width: f.width * scale, height: f.height * scale)
                .insetBy(dx: 2.5, dy: 2.5)
            let shape = NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6)
            theme.line.setFill()
            shape.fill()

            let lines = NSBezierPath()
            for column in 1..<max(display.grid.cols, 1) {
                let x = box.minX + box.width * CGFloat(column) / CGFloat(display.grid.cols)
                lines.move(to: CGPoint(x: x, y: box.minY))
                lines.line(to: CGPoint(x: x, y: box.maxY))
            }
            for row in 1..<max(display.grid.rows, 1) {
                let y = box.minY + box.height * CGFloat(row) / CGFloat(display.grid.rows)
                lines.move(to: CGPoint(x: box.minX, y: y))
                lines.line(to: CGPoint(x: box.maxX, y: y))
            }
            theme.quiet.withAlphaComponent(0.55).setStroke()
            lines.lineWidth = 1
            lines.stroke()
            theme.title.setStroke()
            shape.lineWidth = 1.5
            shape.stroke()

            // On a disc, so a grid line does not run through the number.
            let number = NSAttributedString(string: "\(i + 1)", attributes: [.font: NSFont.systemFont(ofSize: 14, weight: .bold), .foregroundColor: theme.onTitle])
            let words = number.size(), disc = CGRect(x: box.midX - 12, y: box.midY - 12, width: 24, height: 24)
            theme.title.setFill()
            NSBezierPath(ovalIn: disc).fill()
            number.draw(at: CGPoint(x: disc.midX - words.width / 2, y: disc.midY - words.height / 2))
        }
    }
}
