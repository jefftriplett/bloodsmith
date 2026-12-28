import AppKit
import ApplicationServices

/// Brings the nearest window in a direction to the front, whatever app it is in.
enum FocusDirection {
    private struct Candidate {
        var pid: pid_t
        var frame: CGRect
    }

    /// False when there is no window that way.
    static func move(from window: AXWindow, pid: pid_t, x: Double, y: Double) -> Bool {
        guard let here = window.frame else { return false }
        var others = onScreen()
        if let own = others.firstIndex(where: { $0.pid == pid && near($0.frame, here) }) { others.remove(at: own) }
        while let next = Core.toward(here, others.map(\.frame), x: x, y: y) {
            let found = others[next]
            // Only ordinary windows take focus, so skip what apps draw besides them.
            if let match = AXWindow.all(pid: found.pid).first(where: { $0.frame.map { near($0, found.frame) } ?? false }) {
                return focus(match, pid: found.pid)
            }
            others.remove(at: next)
        }
        return false
    }

    static func focus(_ window: AXWindow, pid: pid_t) -> Bool {
        let raised = window.focus()
        // Not only `activate`: from an app that is not active itself, macOS can
        // say yes to that and then do nothing.
        let app = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(app, 1)
        let fronted = AXUIElementSetAttributeValue(app, kAXFrontmostAttribute as CFString, kCFBooleanTrue) == .success
        let activated = NSRunningApplication(processIdentifier: pid)?.activate() ?? false
        return raised && (fronted || activated)
    }

    /// Every app's windows on this Space, front to back. Reading their frames
    /// needs no Screen Recording access; only titles do.
    private static func onScreen() -> [Candidate] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[CFString: Any]] ?? []
        return list.compactMap { info in
            guard info[kCGWindowLayer] as? Int == 0, info[kCGWindowAlpha] as? Double ?? 1 > 0,
                  let pid = info[kCGWindowOwnerPID] as? pid_t, pid != getpid(),
                  let bounds = info[kCGWindowBounds] as? NSDictionary, let frame = CGRect(dictionaryRepresentation: bounds) else { return nil }
            return Candidate(pid: pid, frame: frame)
        }
    }

    private static func near(_ a: CGRect, _ b: CGRect) -> Bool {
        abs(a.minX - b.minX) <= 2 && abs(a.minY - b.minY) <= 2 && abs(a.width - b.width) <= 2 && abs(a.height - b.height) <= 2
    }
}
