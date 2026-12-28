import Foundation

/// Swift side of the Blood core. Rectangles use top-left global coordinates,
/// which is what the Accessibility API uses. Regions are fractions of a display.
enum Core {
    static func place(_ region: CGRect, on display: CGRect, margin: Margin, gap: Double) -> CGRect? {
        var region = bloodsmith_core_Rect(region), display = bloodsmith_core_Rect(display)
        var margin = bloodsmith_core_Margin(margin)
        return result { bloodsmith_place(&region, &display, &margin, gap, &$0) }
    }

    /// Move without resizing. See `anchor` in core/lib.blood for x and y.
    static func anchor(_ window: CGRect, on display: CGRect, margin: Margin, x: Double, y: Double) -> CGRect? {
        var window = bloodsmith_core_Rect(window), display = bloodsmith_core_Rect(display)
        var margin = bloodsmith_core_Margin(margin)
        return result { bloodsmith_anchor(&window, &display, &margin, x, y, &$0) }
    }

    static func carry(_ window: CGRect, from: CGRect, to: CGRect) -> CGRect? {
        var window = bloodsmith_core_Rect(window), from = bloodsmith_core_Rect(from), to = bloodsmith_core_Rect(to)
        return result { bloodsmith_carry(&window, &from, &to, &$0) }
    }

    /// The region covering two grid cells and everything between them.
    static func cells(_ grid: Grid, _ a: Int, _ b: Int) -> CGRect? {
        result { bloodsmith_cells(UInt32(grid.cols), UInt32(grid.rows), UInt32(a), UInt32(b), &$0) }
    }

    /// Index of the display holding most of the window.
    static func display(for window: CGRect, in displays: [CGRect]) -> Int {
        var window = bloodsmith_core_Rect(window)
        let displays = displays.map { bloodsmith_core_Rect($0) }
        return Int(bloodsmith_display(&window, displays, displays.count))
    }

    /// Index of the configured size that fits a display best.
    static func size(for display: (w: Int, h: Int), in sizes: [Config.SizeGrid.Size]) -> Int? {
        let list = sizes.map { bloodsmith_core_Size(w: UInt32($0.w), h: UInt32($0.h), at_least: UInt32($0.at_least)) }
        let index = Int(bloodsmith_size(UInt32(display.w), UInt32(display.h), list, list.count))
        return sizes.indices.contains(index) ? index : nil
    }

    /// Parse a TOML config. The answer is JSON, described in core/lib.blood.
    static func config(toml: Data) -> Data? {
        let text = [UInt8](toml)
        var out = [UInt8](repeating: 0, count: 64 * 1024)
        var length = Int(bloodsmith_config(text, text.count, &out, out.count))
        if length > out.count {
            out = [UInt8](repeating: 0, count: length)
            length = Int(bloodsmith_config(text, text.count, &out, out.count))
        }
        logTrap()
        return length > 0 && length <= out.count ? Data(out[..<length]) : nil
    }

    private static func result(_ call: (inout bloodsmith_core_Rect) -> Int32) -> CGRect? {
        var out = bloodsmith_core_Rect()
        guard call(&out) == 1 else {
            logTrap()
            return nil
        }
        return CGRect(x: out.x, y: out.y, width: out.w, height: out.h)
    }

    private static func logTrap() {
        if blood_last_trap_code() != 0, let message = blood_last_trap_msg() {
            NSLog("Bloodsmith: core trapped: %@", String(cString: message))
        }
    }
}

extension bloodsmith_core_Margin {
    init(_ m: Margin) {
        self.init(top: m.top, right: m.right, bottom: m.bottom, left: m.left)
    }
}

extension bloodsmith_core_Rect {
    init(_ r: CGRect) {
        self.init(x: r.origin.x, y: r.origin.y, w: r.width, h: r.height)
    }
}
