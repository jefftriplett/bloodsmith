import AppKit

struct Display {
    let screen: NSScreen
    /// Usable area (without the menu bar and Dock) in top-left coordinates.
    let area: CGRect

    /// The whole display in points, as "looks like" in System Settings.
    var resolution: (w: Int, h: Int) { (Int(screen.frame.width.rounded()), Int(screen.frame.height.rounded())) }

    /// Without the number macOS adds to tell two of the same model apart.
    var plainName: String {
        screen.localizedName.replacingOccurrences(of: #" \(\d+\)$"#, with: "", options: .regularExpression)
    }

    /// The display a config means. "WQX DP" also matches "WQX DP (2)".
    static func named(_ name: String, in displays: [Display]) -> Display? {
        displays.first { $0.screen.localizedName == name } ?? displays.first { $0.plainName == name }
    }

    /// AppKit's origin is the bottom-left of the first screen, so flip y.
    static func all() -> [Display] {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return [] }
        return screens.map { screen in
            let f = screen.visibleFrame
            return Display(screen: screen, area: CGRect(x: f.minX, y: primary.frame.maxY - f.maxY, width: f.width, height: f.height))
        }
    }
}
