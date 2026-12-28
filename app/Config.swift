import Carbon.HIToolbox
import Foundation

struct Grid: Codable, Equatable {
    var cols: Int
    var rows: Int
}

/// Points kept free at each edge of a display.
struct Margin: Codable {
    var top, right, bottom, left: Double
}

/// What a shortcut does. The names match `is_command` in core/config.blood.
enum Command: String, Codable {
    case region, anchor, undo, restore, grid, reload, app
    case nextDisplay = "next-display"
    case previousDisplay = "previous-display"
}

/// A checked config, as the Blood core hands it over.
struct Config: Codable {
    struct DisplayGrid: Codable {
        var name: String
        var grid: Grid
    }

    struct Region: Codable {
        var x, y, w, h: Double
        var rect: CGRect { CGRect(x: x, y: y, width: w, height: h) }
    }

    struct Hotkey: Codable {
        var keys: String
        var mods: Int
        var code: Int
        var command: Command
        var title: String
        var part: Region

        /// Apps given by bundle ID show their real name.
        var menuTitle: String {
            guard command == .app, let url = AppToggle.find(title) else { return title }
            return url.deletingPathExtension().lastPathComponent
        }

        /// The core's bits are ctrl 1, alt 2, shift 4, cmd 8.
        var carbonModifiers: Int {
            (mods & 1 != 0 ? controlKey : 0) | (mods & 2 != 0 ? optionKey : 0)
                | (mods & 4 != 0 ? shiftKey : 0) | (mods & 8 != 0 ? cmdKey : 0)
        }
    }

    var margin: Margin
    var gap: Double
    var grid: Grid
    var displays: [DisplayGrid]
    var hotkeys: [Hotkey]

    /// The exact display name wins. Without one, "WQX DP" matches "WQX DP (2)".
    func grid(for name: String) -> Grid {
        if let exact = displays.first(where: { $0.name == name }) { return exact.grid }
        let plain = name.replacingOccurrences(of: #" \(\d+\)$"#, with: "", options: .regularExpression)
        return displays.first { $0.name == plain }?.grid ?? grid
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

    private static func stamp() -> [Int] {
        var s = stat()
        guard stat(Config.userFile.path, &s) == 0 else { return [] }
        return [Int(s.st_ino), Int(s.st_size), s.st_mtimespec.tv_sec, s.st_mtimespec.tv_nsec]
    }
}
