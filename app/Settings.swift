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

/// One change made in the Settings tab.
enum SettingsChange {
    case startAtLogin(Bool)
    case place(IconPlace)
    case theme(String)
    case margin(Margin)
    case gap(Double)
    case grid(Grid)

    /// Where it goes in the config, and its value as TOML.
    var edit: (path: String, value: String)? {
        switch self {
        case .startAtLogin: return nil
        case .place(let place): return ("show-in", "\"\(place.rawValue)\"")
        case .theme(let name): return ("theme", "\"\(name)\"")
        case .gap(let gap): return ("layout.gap", Self.number(gap))
        case .grid(let grid): return ("grid.default", "\"\(grid.cols)x\(grid.rows)\"")
        case .margin(let m):
            if m.isEven { return ("layout.margin", Self.number(m.top)) }
            let edges = [("top", m.top), ("right", m.right), ("bottom", m.bottom), ("left", m.left)].filter { $0.1 != 0 }
            return ("layout.margin", "{ " + edges.map { "\($0.0) = \(Self.number($0.1))" }.joined(separator: ", ") + " }")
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

    /// Change one setting in your config, keeping everything else in it.
    static func change(_ path: String, to value: String) throws {
        try makeUserFile()
        // Write through a symlink into a dotfiles repo, not over it.
        let file = userFile.resolvingSymlinksInPath()
        let new = try Core.edit(toml: try Data(contentsOf: file), path: path, value: value)
        try new.write(to: file, options: .atomic)
    }
}
