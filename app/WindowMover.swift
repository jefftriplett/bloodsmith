import AppKit
import ApplicationServices

/// An Accessibility window that can be used as a dictionary key.
struct AXWindow: Hashable {
    let element: AXUIElement

    static func == (a: AXWindow, b: AXWindow) -> Bool { CFEqual(a.element, b.element) }
    func hash(into hasher: inout Hasher) { hasher.combine(CFHash(element)) }

    static func focused(pid: pid_t) -> AXWindow? {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXFocusedWindowAttribute as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return AXWindow(element: value as! AXUIElement)
    }

    var frame: CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard read(kAXPositionAttribute, .cgPoint, &origin), read(kAXSizeAttribute, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// Size, position, size: macOS limits a window's size to the display it is
    /// on, so the first resize may fall short until the window has moved.
    func setFrame(_ frame: CGRect) -> Bool {
        _ = write(kAXSizeAttribute, .cgSize, frame.size)
        let moved = write(kAXPositionAttribute, .cgPoint, frame.origin)
        let sized = write(kAXSizeAttribute, .cgSize, frame.size)
        return moved && sized
    }

    private func read<T>(_ name: String, _ type: AXValueType, _ out: inout T) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return false }
        return AXValueGetValue(value as! AXValue, type, &out)
    }

    private func write<T>(_ name: String, _ type: AXValueType, _ new: T) -> Bool {
        var new = new
        guard let value = AXValueCreate(type, &new) else { return false }
        return AXUIElementSetAttributeValue(element, name as CFString, value) == .success
    }
}

/// Moves windows and remembers where each one was. Every move is recorded,
/// so undo also works after maximize and display moves.
final class WindowMover {
    private var previous: [AXWindow: CGRect] = [:]

    @discardableResult
    func perform(_ action: Action, on window: AXWindow) -> Bool {
        guard let now = window.frame,
              let target = Core.plan(action, window: now, displays: Displays.usable()) else { return false }
        previous[window] = now
        return window.setFrame(target)
    }

    /// Undo twice to get back to where you started.
    @discardableResult
    func undo(on window: AXWindow) -> Bool {
        guard let now = window.frame, let back = previous[window] else { return false }
        previous[window] = now
        return window.setFrame(back)
    }

    func forget(pid: pid_t) {
        previous = previous.filter { entry in
            var owner: pid_t = 0
            return AXUIElementGetPid(entry.key.element, &owner) == .success && owner != pid
        }
    }
}
