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

    /// The app's ordinary windows and dialogs on this Space, front to back.
    static func all(pid: pid_t) -> [AXWindow] {
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(app, kAXWindowsAttribute as CFString, &value) == .success,
              let elements = value as? [AXUIElement] else { return [] }
        return elements.map(AXWindow.init).filter {
            [kAXStandardWindowSubrole, kAXDialogSubrole].contains($0.attribute(kAXSubroleAttribute) as? String)
        }
    }

    /// Not a dialog.
    var isStandard: Bool { attribute(kAXSubroleAttribute) as? String == kAXStandardWindowSubrole }
    var title: String { attribute(kAXTitleAttribute) as? String ?? "" }
    var isMinimized: Bool { attribute(kAXMinimizedAttribute) as? Bool ?? false }

    /// Bring to the front of its app, out of the Dock if needed.
    func focus() -> Bool {
        if isMinimized { AXUIElementSetAttributeValue(element, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
        AXUIElementSetAttributeValue(element, kAXMainAttribute as CFString, kCFBooleanTrue)
        return AXUIElementPerformAction(element, kAXRaiseAction as CFString) == .success
    }

    private func attribute(_ name: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success ? value : nil
    }

    var frame: CGRect? {
        var origin = CGPoint.zero
        var size = CGSize.zero
        guard read(kAXPositionAttribute, .cgPoint, &origin), read(kAXSizeAttribute, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    /// False when the app keeps its window at one size.
    var isResizable: Bool {
        var can: DarwinBoolean = true
        return AXUIElementIsAttributeSettable(element, kAXSizeAttribute as CFString, &can) != .success || can.boolValue
    }

    /// Only moves a window that cannot be resized.
    ///
    /// Size, position, size: macOS limits a window's size to the display it is
    /// on, so the first resize may fall short until the window has moved.
    func setFrame(_ frame: CGRect) -> Bool {
        guard isResizable else { return setPosition(frame.origin) }
        _ = write(kAXSizeAttribute, .cgSize, frame.size)
        let moved = write(kAXPositionAttribute, .cgPoint, frame.origin)
        let sized = write(kAXSizeAttribute, .cgSize, frame.size)
        return moved && sized
    }

    func setPosition(_ origin: CGPoint) -> Bool { write(kAXPositionAttribute, .cgPoint, origin) }

    private func read<T: BitwiseCopyable>(_ name: String, _ type: AXValueType, _ out: inout T) -> Bool {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success,
              let value, CFGetTypeID(value) == AXValueGetTypeID() else { return false }
        return AXValueGetValue(value as! AXValue, type, &out)
    }

    private func write<T: BitwiseCopyable>(_ name: String, _ type: AXValueType, _ new: T) -> Bool {
        var new = new
        guard let value = AXValueCreate(type, &new) else { return false }
        return AXUIElementSetAttributeValue(element, name as CFString, value) == .success
    }
}

/// Moves windows and remembers where each one was. Every move is recorded,
/// so undo also works after maximize, grid and display moves.
final class WindowMover {
    private var previous: [AXWindow: CGRect] = [:]
    /// Where each window was before its first move, until it is restored.
    private var original: [AXWindow: CGRect] = [:]

    /// The last move by a shortcut with several regions, and where it left the window.
    private var turn: (window: AXWindow, keys: String, step: Int, frame: CGRect)?

    /// Where a hotkey would put a window, or nil when it does not move windows.
    /// `step` is for one with several regions.
    static func target(_ hotkey: Config.Hotkey, step: Int = 0, window: CGRect, config: Config) -> CGRect? {
        let areas = Display.all().map(\.area)
        guard !areas.isEmpty else { return nil }
        let here = Core.display(for: window, in: areas)
        switch hotkey.command {
        case .region:
            return Core.place(hotkey.steps[step % hotkey.steps.count].rect, on: areas[here], margin: config.margin, gap: config.gap)
        case .anchor:
            return Core.anchor(window, on: areas[here], margin: config.margin, x: hotkey.part.x, y: hotkey.part.y)
        case .nextDisplay:
            return Core.carry(window, from: areas[here], to: areas[(here + 1) % areas.count])
        case .previousDisplay:
            return Core.carry(window, from: areas[here], to: areas[(here + areas.count - 1) % areas.count])
        case .focus, .layout, .copyLayout, .undo, .restore, .grid, .reload, .cheatSheet, .hints, .shell, .app:
            return nil
        }
    }

    @discardableResult
    func perform(_ hotkey: Config.Hotkey, on window: AXWindow, config: Config) -> Bool {
        guard let now = window.frame else { return false }
        // Pressed again, and nothing else has moved the window since.
        var step = 0
        if let turn, turn.window == window, turn.keys == hotkey.keys, turn.frame == now { step = (turn.step + 1) % hotkey.steps.count }
        guard let target = Self.target(hotkey, step: step, window: now, config: config),
              fit(window, to: target, config: config) else { return false }
        turn = hotkey.cycle.isEmpty ? nil : window.frame.map { (window, hotkey.keys, step, $0) }
        return true
    }

    /// Move, then keep all of the window on the display if its app has a
    /// minimum size bigger than `target`.
    @discardableResult
    func fit(_ window: AXWindow, to target: CGRect, config: Config) -> Bool {
        guard move(window, to: target) else { return false }
        guard var now = window.frame, let first = Self.settled(now, target: target, config: config), first != now else { return true }
        // Some apps answer before they have finished resizing, so look again.
        for _ in 0..<5 {
            usleep(40_000)
            guard let next = window.frame else { return true }
            if next == now { break }
            now = next
        }
        if let spot = Self.settled(now, target: target, config: config), spot != now { _ = window.setPosition(spot.origin) }
        return true
    }

    static func settled(_ window: CGRect, target: CGRect, config: Config) -> CGRect? {
        let areas = Display.all().map(\.area)
        guard !areas.isEmpty else { return nil }
        return Core.settle(window, target: target, on: areas[Core.display(for: target, in: areas)], margin: config.margin)
    }

    @discardableResult
    func move(_ window: AXWindow, to target: CGRect) -> Bool {
        guard let now = window.frame else { return false }
        previous[window] = now
        if original[window] == nil { original[window] = now }
        return window.setFrame(target)
    }

    /// Undo twice to get back to where you started.
    @discardableResult
    func undo(on window: AXWindow) -> Bool {
        guard let back = previous[window] else { return false }
        return move(window, to: back)
    }

    /// Back to where the window was before Bloodsmith first moved it.
    @discardableResult
    func restore(_ window: AXWindow) -> Bool {
        guard let start = original[window], move(window, to: start) else { return false }
        original[window] = nil
        return true
    }

    func forget(pid: pid_t) {
        func others(_ frames: [AXWindow: CGRect]) -> [AXWindow: CGRect] {
            frames.filter { entry in
                var owner: pid_t = 0
                return AXUIElementGetPid(entry.key.element, &owner) == .success && owner != pid
            }
        }
        previous = others(previous)
        original = others(original)
    }
}
