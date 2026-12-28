import AppKit

struct Display {
    let screen: NSScreen
    /// Usable area (without the menu bar and Dock) in top-left coordinates.
    let area: CGRect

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
