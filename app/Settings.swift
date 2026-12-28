import AppKit

/// What the Settings and Displays tabs show.
struct SettingsValues: Equatable {
    var place: IconPlace
    /// The name in the config, which may be one of the user's own themes.
    var theme: String
    var margin: Margin
    var gap: Double
    var grid: Grid
    /// Some displays get another grid from the config.
    var hasOtherGrids: Bool
    var displays: [DisplayInfo]
    var startsAtLogin: Bool
    var loginNote: String
    /// Set while the config has a mistake, since it cannot be changed safely then.
    var isLocked: Bool

    static let themes = [("blood", "Blood"), ("blood-light", "Blood Light"), ("dracula", "Dracula")]

    init(_ config: Config, isLocked: Bool) {
        place = config.show_in
        theme = config.theme_name
        margin = config.margin
        gap = config.gap
        grid = config.grid
        hasOtherGrids = !config.resolutions.isEmpty || !config.displays.isEmpty
        displays = DisplayInfo.all(config)
        startsAtLogin = LoginItem.isOn
        loginNote = LoginItem.isWaiting ? "Allow it in System Settings > General > Login Items." : ""
        self.isLocked = isLocked
    }
}

/// Where a change goes in the config, and its value as TOML. An empty value
/// removes the setting.
struct ConfigEdit {
    var path: String
    var value: String
}

/// One change made in the window.
enum SettingsChange {
    case startAtLogin(Bool)
    case place(IconPlace)
    case theme(String)
    case margin(Margin)
    case gap(Double)
    case grid(Grid)
    case displayGrid(DisplayInfo, Grid)
    case displayScope(DisplayInfo, GridScope)

    var edits: [ConfigEdit] {
        switch self {
        case .startAtLogin: return []
        case .place(let place): return [.init(path: "show-in", value: "\"\(place.rawValue)\"")]
        case .theme(let name): return [.init(path: "theme", value: "\"\(name)\"")]
        case .gap(let gap): return [.init(path: "layout.gap", value: Self.number(gap))]
        case .grid(let grid): return [.init(path: "grid.default", value: "\"\(grid.cols)x\(grid.rows)\"")]
        case .displayGrid(let display, let grid): return display.edits(grid: grid)
        case .displayScope(let display, let scope): return display.edits(scope: scope)
        case .margin(let m):
            if m.isEven { return [.init(path: "layout.margin", value: Self.number(m.top))] }
            let edges = [("top", m.top), ("right", m.right), ("bottom", m.bottom), ("left", m.left)].filter { $0.1 != 0 }
            return [.init(path: "layout.margin", value: "{ " + edges.map { "\($0.0) = \(Self.number($0.1))" }.joined(separator: ", ") + " }")]
        }
    }

    static func number(_ n: Double) -> String { n == n.rounded() ? String(Int(n)) : String(n) }
}

extension Config {
    /// Your config, made from the default one the first time.
    static func makeUserFile() throws {
        guard !FileManager.default.fileExists(atPath: userFile.path) else { return }
        try FileManager.default.createDirectory(at: userFile.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.copyItem(at: defaultFile, to: userFile)
    }

    /// Change your config, keeping everything else in it. Saves all or nothing.
    static func change(_ edits: [ConfigEdit]) throws {
        try makeUserFile()
        // Write through a symlink into a dotfiles repo, not over it.
        let file = userFile.resolvingSymlinksInPath()
        let new = try edits.reduce(try Data(contentsOf: file)) { try Core.edit(toml: $0, path: $1.path, value: $1.value) }
        try new.write(to: file, options: .atomic)
    }
}
