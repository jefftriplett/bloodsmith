import AppKit

/// Swift side of the Blood core. Rectangles use top-left global coordinates,
/// which is what the Accessibility API uses.
enum Core {
    static func plan(_ action: Action, window: CGRect, displays: [CGRect]) -> CGRect? {
        var window = bloodsmith_core_Rect(window)
        let displays = displays.map { bloodsmith_core_Rect($0) }
        var out = bloodsmith_core_Rect()
        guard bloodsmith_plan(action.rawValue, &window, displays, displays.count, &out) == 1 else {
            if blood_last_trap_code() != 0, let message = blood_last_trap_msg() {
                NSLog("Bloodsmith: core trapped: %@", String(cString: message))
            }
            return nil
        }
        return CGRect(x: out.x, y: out.y, width: out.w, height: out.h)
    }
}

extension bloodsmith_core_Rect {
    init(_ r: CGRect) {
        self.init(x: r.origin.x, y: r.origin.y, w: r.width, h: r.height)
    }
}

enum Displays {
    /// Usable area of each display (without the menu bar and Dock).
    /// AppKit's origin is the bottom-left of the first screen, so flip y.
    static func usable() -> [CGRect] {
        let screens = NSScreen.screens
        guard let primary = screens.first else { return [] }
        return screens.map { screen in
            let f = screen.visibleFrame
            return CGRect(x: f.minX, y: primary.frame.maxY - f.maxY, width: f.width, height: f.height)
        }
    }
}
