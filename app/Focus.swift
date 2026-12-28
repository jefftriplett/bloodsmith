import AppKit

/// Keeps a freshly opened overlay from closing because another app took the
/// keyboard at that moment. After that, losing the keyboard closes it.
struct FocusGrace {
    private let opened = Date()

    /// True when `panel` took the keyboard back, so the overlay should stay.
    func hold(_ panel: NSPanel?) -> Bool {
        guard let panel, -opened.timeIntervalSinceNow < 0.5 else { return false }
        panel.makeKeyAndOrderFront(nil)
        return true
    }
}
