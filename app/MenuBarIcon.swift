import AppKit

/// The app icon's drop, cut into three windows, in one color for the menu bar.
/// tools/icon.swift draws the big one.
enum MenuBarIcon {
    static let drop: NSImage = {
        let image = NSImage(size: NSSize(width: 18, height: 18), flipped: false) { _ in
            let middle = NSPoint(x: 8.5, y: 6.5), radius: CGFloat = 5.5, top = NSPoint(x: 8.5, y: 17.5)
            let drop = NSBezierPath()
            drop.move(to: top)
            drop.curve(to: NSPoint(x: middle.x + radius, y: middle.y), controlPoint1: NSPoint(x: 9.9, y: 14.2), controlPoint2: NSPoint(x: 14, y: 10.2))
            drop.appendArc(withCenter: middle, radius: radius, startAngle: 0, endAngle: 180, clockwise: true)
            drop.curve(to: top, controlPoint1: NSPoint(x: 3, y: 10.2), controlPoint2: NSPoint(x: 7.1, y: 14.2))
            drop.close()
            drop.addClip()
            // On whole points, so the gaps stay sharp on any display. That puts the
            // drop half a point left of center, which does not show.
            NSColor.black.setFill()
            NSRect(x: 0, y: 0, width: 8, height: 18).fill()
            NSRect(x: 9, y: 7, width: 8, height: 11).fill()
            NSRect(x: 9, y: 0, width: 8, height: 6).fill()
            return true
        }
        image.isTemplate = true
        return image
    }()
}
