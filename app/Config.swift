import Carbon.HIToolbox
import Foundation

struct Grid: Codable, Equatable {
    var cols: Int
    var rows: Int
}

/// Points kept free at each edge of a display.
struct Margin: Codable, Equatable {
    var top, right, bottom, left: Double

    var isEven: Bool { top == right && right == bottom && bottom == left }
}

/// What a shortcut does. The names match `is_command` in core/config.blood.
enum Command: String, Codable {
    case region, anchor, focus, layout, undo, restore, grid, hints, reload, app
    case nextDisplay = "next-display"
    case previousDisplay = "previous-display"
    case cheatSheet = "cheat-sheet"
    case copyLayout = "copy-layout"
    /// From `[commands]`.
    case shell
}

/// Groups of shortcuts, by the title they are shown under.
enum Section: String {
    case resize = "Resize", move = "Move", apps = "Apps", commands = "Commands", bloodsmith = "Bloodsmith"
}

/// Where Bloodsmith's icon is.
enum IconPlace: String, Codable {
    case menuBar = "menu-bar", dock, both, none

    var inMenuBar: Bool { self == .menuBar || self == .both }
    var inDock: Bool { self == .dock || self == .both }
}

/// A checked config, as the Blood core hands it over.
struct Config: Codable {
    struct DisplayGrid: Codable {
        var name: String
        var grid: Grid
    }

    struct Color: Codable {
        var name: String
        var rgb: Int
    }

    struct SizeGrid: Codable {
        struct Size: Codable, Equatable {
            var w, h, at_least: Int
        }

        /// As written in the config.
        var key: String
        var size: Size
        var grid: Grid
    }

    struct Region: Codable {
        var x, y, w, h: Double
        var rect: CGRect { CGRect(x: x, y: y, width: w, height: h) }
    }

    struct NamedRegion: Codable {
        var name: String
        var part: Region
    }

    /// Where the windows of each app go.
    struct Layout: Codable {
        struct Place: Codable {
            var app: String
            var part: Region
            /// Empty to stay on the display the window is on.
            var display: String
        }

        var name: String
        var places: [Place]
    }

    struct Hotkey: Codable {
        var keys: String
        var mods: Int
        var code: Int
        var command: Command
        var title: String
        var run: String
        var part: Region
        /// Where pressing it again goes, after `part`.
        var cycle: [Region]

        /// For a region, everywhere it goes in turn.
        var steps: [Region] { [part] + cycle }

        /// What it does, for the menu and the cheat sheet.
        var label: String {
            let words = title.replacingOccurrences(of: "-", with: " ")
            switch command {
            // Apps given by bundle ID show their real name.
            case .app: return AppToggle.find(title)?.deletingPathExtension().lastPathComponent ?? title
            case .shell: return title.count > 32 ? title.prefix(31) + "…" : title
            case .region: return words.prefix(1).uppercased() + words.dropFirst()
            case .anchor:
                let place = words.replacingOccurrences(of: "anchor ", with: "")
                return "To \(place)" + (part.x < 0 || part.y < 0 ? " edge" : place == "center" ? "" : " corner")
            case .focus:
                return part.y == 0 ? "Focus window to the \(part.x < 0 ? "left" : "right")" : "Focus window \(part.y < 0 ? "above" : "below")"
            case .nextDisplay: return "To next display"
            case .previousDisplay: return "To previous display"
            case .layout: return "Arrange windows: \(title)"
            case .copyLayout: return "Copy windows as a layout"
            case .undo: return "Undo last move"
            case .restore: return "Restore original place"
            case .grid: return "Choose on a grid"
            case .hints: return "Label this app's windows"
            case .reload: return "Reload config"
            case .cheatSheet: return "Show shortcuts"
            }
        }

        /// Where the menu and the cheat sheet list it.
        var section: Section {
            switch command {
            case .region: .resize
            case .anchor, .nextDisplay, .previousDisplay, .undo, .restore, .grid, .layout, .copyLayout: .move
            case .hints, .focus, .app: .apps
            case .shell: .commands
            case .reload, .cheatSheet: .bloodsmith
            }
        }

        /// "hyper ⇧" when the shortcut holds everything hyper stands for.
        func modifierText(hyper: Int) -> String {
            guard hyper != 0, mods & hyper == hyper else { return Config.symbols(mods) }
            let rest = Config.symbols(mods & ~hyper)
            return rest.isEmpty ? "hyper" : "hyper \(rest)"
        }

        var keySymbol: String {
            let key = (keys.split(separator: "+").last ?? "").trimmingCharacters(in: .whitespaces).lowercased()
            let symbols = ["left": "←", "right": "→", "up": "↑", "down": "↓", "return": "↩", "enter": "↩", "space": "␣", "tab": "⇥",
                           "escape": "⎋", "delete": "⌫", "forwarddelete": "⌦", "home": "↖", "end": "↘", "pageup": "⇞", "pagedown": "⇟"]
            return symbols[key] ?? key.uppercased()
        }

        /// The core's bits are ctrl 1, alt 2, shift 4, cmd 8.
        var carbonModifiers: Int {
            (mods & 1 != 0 ? controlKey : 0) | (mods & 2 != 0 ? optionKey : 0)
                | (mods & 4 != 0 ? shiftKey : 0) | (mods & 8 != 0 ? cmdKey : 0)
        }
    }

    /// The same bits as a hotkey's `mods`, or 0 when it is not set.
    var hyper: Int
    var show_in: IconPlace
    /// What the config calls the theme, which may be one of its own.
    var theme_name: String
    /// A built-in theme, and the colors a custom theme changes. See `Theme.of`.
    var theme: String
    var colors: [Color]
    var margin: Margin
    var gap: Double
    var grid: Grid
    var resolutions: [SizeGrid]
    var displays: [DisplayGrid]
    var regions: [NamedRegion]
    var layouts: [Layout]
    var hotkeys: [Hotkey]

    /// In the order macOS uses.
    static func symbols(_ mods: Int) -> String {
        (mods & 1 != 0 ? "⌃" : "") + (mods & 2 != 0 ? "⌥" : "") + (mods & 4 != 0 ? "⇧" : "") + (mods & 8 != 0 ? "⌘" : "")
    }

    /// A display's name wins over its resolution. An exact name wins over
    /// "WQX DP", which also matches "WQX DP (2)".
    func grid(for display: Display) -> (grid: Grid, rule: GridRule) {
        let name = display.screen.localizedName, plain = display.plainName
        if let named = displays.first(where: { $0.name == name }) ?? displays.first(where: { $0.name == plain }) {
            return (named.grid, .name(named.name))
        }
        return sizeGrid(for: display.resolution, in: resolutions)
    }

    /// What applies once a display has no rule for its own name or size.
    func fallbackGrid(for display: Display) -> (grid: Grid, rule: GridRule) {
        sizeGrid(for: display.resolution, in: resolutions.filter { $0.size.at_least == 1 })
    }

    /// The config's rule for exactly this size, if it has one.
    func exactSize(for display: Display) -> SizeGrid? {
        resolutions.first { $0.size.at_least == 0 && $0.size.w == display.resolution.w && $0.size.h == display.resolution.h }
    }

    private func sizeGrid(for size: (w: Int, h: Int), in sizes: [SizeGrid]) -> (Grid, GridRule) {
        guard let i = Core.size(for: size, in: sizes.map(\.size)) else { return (grid, .base) }
        return (sizes[i].grid, sizes[i].size.at_least == 1 ? .minimum(sizes[i].size) : .size(sizes[i].key))
    }
}

/// What in the config gives a display its grid.
enum GridRule: Equatable {
    /// An entry in `[grid.displays]`, as written there.
    case name(String)
    /// An entry in `[grid.resolutions]` for one size, as written there.
    case size(String)
    /// One with a plus.
    case minimum(Config.SizeGrid.Size)
    /// `default`.
    case base

    /// For `--plan`.
    var words: String {
        switch self {
        case .name: "by name"
        case .size, .minimum: "by resolution"
        case .base: "default"
        }
    }
}

struct ConfigError: Error, CustomStringConvertible {
    let description: String
}

extension Config {
    private struct Answer: Codable {
        var error: String
        var config: Config?
    }

    static let userFile = URL(fileURLWithPath: ProcessInfo.processInfo.environment["BLOODSMITH_CONFIG"]
        ?? NSHomeDirectory() + "/.config/bloodsmith/config.toml")

    static var defaultFile: URL { Bundle.main.url(forResource: "config.default", withExtension: "toml")! }

    static func load(_ file: URL) throws -> Config {
        let text: Data
        do { text = try Data(contentsOf: file) } catch { throw ConfigError(description: error.localizedDescription) }
        guard let json = Core.config(toml: text) else { throw ConfigError(description: "the config reader failed") }
        let answer: Answer
        do { answer = try JSONDecoder().decode(Answer.self, from: json) } catch {
            throw ConfigError(description: "the config reader gave an unexpected answer: \(error)")
        }
        guard let config = answer.config else { throw ConfigError(description: answer.error) }
        return config
    }
}

/// Watches the config by asking for its details every two seconds. Editors that
/// replace the file and symlinks into a dotfiles repo both work that way.
final class ConfigWatcher {
    private var timer: Timer?
    private var last = ConfigWatcher.stamp()

    init(onChange: @escaping () -> Void) {
        timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
            let now = ConfigWatcher.stamp()
            guard let self, now != self.last else { return }
            self.last = now
            onChange()
        }
        timer?.tolerance = 1
    }

    /// Take the file as it is now, after changing it here.
    func skip() { last = Self.stamp() }

    private static func stamp() -> [Int] {
        var s = stat()
        guard stat(Config.userFile.path, &s) == 0 else { return [] }
        return [Int(s.st_ino), Int(s.st_size), s.st_mtimespec.tv_sec, s.st_mtimespec.tv_nsec]
    }
}
