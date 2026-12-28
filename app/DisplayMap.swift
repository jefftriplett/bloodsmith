import AppKit

/// One display as the Displays tab shows it.
struct DisplayInfo: Equatable {
    var name: String
    /// The whole display, in points from the main display's top-left corner.
    var frame: CGRect
    var isMain: Bool
    var grid: Grid
    /// What chose the grid.
    var rule: GridRule
    /// What applies without a rule for this display's own name or size.
    var fallback: GridRule
    /// The config has a rule for exactly this size, used or not.
    var hasSizeRule: Bool

    /// Top row first, each from left to right, which is also how they are numbered.
    static func all(_ config: Config) -> [DisplayInfo] {
        guard let top = NSScreen.screens.first?.frame.maxY else { return [] }
        return Display.all().enumerated().map { i, display in
            let f = display.screen.frame, (grid, rule) = config.grid(for: display)
            return DisplayInfo(name: display.screen.localizedName, frame: CGRect(x: f.minX, y: top - f.maxY, width: f.width, height: f.height),
                               isMain: i == 0, grid: grid, rule: rule,
                               fallback: config.fallbackGrid(for: display).rule, hasSizeRule: config.exactSize(for: display) != nil)
        }.sorted { ($0.frame.minY, $0.frame.minX) < ($1.frame.minY, $1.frame.minX) }
    }
}

/// Who a grid chosen in the Displays tab is for.
enum GridScope {
    case name, size, fallback
}

extension DisplayInfo {
    var scope: GridScope {
        switch rule {
        case .name: .name
        case .size: .size
        case .minimum, .base: .fallback
        }
    }

    /// The choices, with the words for each. Going from a name back to the
    /// fallback is left out when a rule for the size would get in between.
    var scopes: [(scope: GridScope, title: String)] {
        var name = "Only this display"
        if case .name(let key) = rule, key != self.name { name = "Every \(key)" }
        let size = "Every \(Int(frame.width.rounded())) x \(Int(frame.height.rounded()))"
        let rest = switch fallback {
        case .minimum(let s): s.h > 0 ? "\(s.w) x \(s.h) and up" : "\(s.w) wide and up"
        default: "Default grid"
        }
        return [(.name, name), (.size, size)] + (scope == .name && hasSizeRule ? [] : [(.fallback, rest)])
    }

    private var ownName: String { Self.path("displays", name) }
    private var ownSize: String { Self.path("resolutions", "\(Int(frame.width.rounded()))x\(Int(frame.height.rounded()))") }

    /// Where the rule in use is, or nil when it is not only about this display's
    /// name or size, and so should not change from here.
    private var used: String? {
        switch rule {
        case .name(let key): Self.path("displays", key)
        case .size(let key): Self.path("resolutions", key)
        case .minimum, .base: nil
        }
    }

    /// Edits for another grid: in the rule in use, or a new one for this size.
    func edits(grid: Grid) -> [ConfigEdit] { [.set(used ?? ownSize, grid)] }

    /// Edits for another scope. The grid stays the same, unless the config
    /// already has one for the new scope.
    func edits(scope new: GridScope) -> [ConfigEdit] {
        let remove = used.map { [ConfigEdit(path: $0, value: "")] } ?? []
        switch new {
        case scope: return []
        case .name: return [.set(ownName, grid)]
        case .size: return (scope == .name ? remove : []) + (hasSizeRule ? [] : [.set(ownSize, grid)])
        case .fallback: return remove
        }
    }

    private static func path(_ section: String, _ key: String) -> String {
        "grid.\(section).\"" + key.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}

private extension ConfigEdit {
    static func set(_ path: String, _ grid: Grid) -> ConfigEdit { .init(path: path, value: "\"\(grid.cols)x\(grid.rows)\"") }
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
