import AppKit

/// Colors for everything Bloodsmith draws. The names match `is_theme` in core/config.blood.
struct Theme: Equatable {
    var background, line, text, quiet, title, section, key: NSColor
    /// Status marks, and text on top of `title`.
    var good, warn, bad, onTitle: NSColor

    static func named(_ name: String) -> Theme {
        switch name {
        case "dracula":
            Theme(background: hex(0x282A36), line: hex(0x44475A), text: hex(0xF8F8F2), quiet: hex(0x9EABD1),
                  title: hex(0xBD93F9), section: hex(0x8BE9FD), key: hex(0xFF79C6),
                  good: hex(0x50FA7B), warn: hex(0xF1FA8C), bad: hex(0xFF5555), onTitle: hex(0x282A36))
        case "blood-light":
            Theme(background: hex(0xFFF7F5), line: hex(0xF3D9D5), text: hex(0x2B0B0D), quiet: hex(0x855553),
                  title: hex(0x8F0D18), section: hex(0xA3222B), key: hex(0xB3121D),
                  good: hex(0x2E7D32), warn: hex(0xA85B00), bad: hex(0xB3121D), onTitle: hex(0xFFFFFF))
        default:
            Theme(background: hex(0x140809), line: hex(0x3A1216), text: hex(0xF7E9E6), quiet: hex(0xB98F8C),
                  title: hex(0xE5383B), section: hex(0xE0A458), key: hex(0xFF6B6B),
                  good: hex(0x86C06C), warn: hex(0xE0A458), bad: hex(0xFF6B6B), onTitle: hex(0x140809))
        }
    }

    /// The built-in theme with a custom theme's colors on top.
    static func of(_ config: Config) -> Theme {
        var theme = named(config.theme)
        for color in config.colors {
            let new = hex(color.rgb)
            switch color.name {
            case "background": theme.background = new
            case "line": theme.line = new
            case "text": theme.text = new
            case "quiet": theme.quiet = new
            case "title": theme.title = new
            case "on-title": theme.onTitle = new
            case "section": theme.section = new
            case "key": theme.key = new
            case "good": theme.good = new
            case "warn": theme.warn = new
            case "bad": theme.bad = new
            default: break
            }
        }
        return theme
    }

    /// Whether controls drawn by macOS should be their dark versions.
    var isDark: Bool { background.usingColorSpace(.sRGB).map { $0.redComponent * 0.3 + $0.greenComponent * 0.59 + $0.blueComponent * 0.11 < 0.5 } ?? true }

    private static func hex(_ rgb: Int) -> NSColor {
        NSColor(srgbRed: CGFloat(rgb >> 16 & 0xFF) / 255, green: CGFloat(rgb >> 8 & 0xFF) / 255, blue: CGFloat(rgb & 0xFF) / 255, alpha: 1)
    }
}
