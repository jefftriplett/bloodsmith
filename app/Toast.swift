import AppKit

/// A short message in the middle of the screen that fades by itself. It never
/// takes focus or clicks, so the window being worked on stays the focused one.
final class Toast {
    private var panel: NSPanel?
    var theme = Theme.named("")

    func show(_ text: String, symbol: String, seconds: TimeInterval = 1.2) {
        panel?.orderOut(nil)
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }

        let icon = NSImageView(image: NSImage(systemSymbolName: symbol, accessibilityDescription: nil) ?? NSImage())
        icon.symbolConfiguration = .init(pointSize: 22, weight: .medium)
        icon.contentTintColor = symbol.hasPrefix("checkmark") ? theme.good : symbol.hasPrefix("exclamationmark") ? theme.warn : theme.key
        icon.setContentHuggingPriority(.required, for: .horizontal)
        let label = NSTextField(wrappingLabelWithString: text)
        label.font = .systemFont(ofSize: 16, weight: .medium)
        label.textColor = theme.text
        label.isSelectable = false
        label.preferredMaxLayoutWidth = 420
        let row = NSStackView(views: [icon, label])
        row.spacing = 12
        row.edgeInsets = NSEdgeInsets(top: 16, left: 20, bottom: 16, right: 20)

        let back = NSView()
        back.wantsLayer = true
        back.layer?.backgroundColor = theme.background.withAlphaComponent(0.95).cgColor
        back.layer?.borderColor = theme.line.cgColor
        back.layer?.borderWidth = 1
        back.layer?.cornerRadius = 14
        back.layer?.masksToBounds = true
        row.translatesAutoresizingMaskIntoConstraints = false
        back.addSubview(row)
        NSLayoutConstraint.activate([
            row.leadingAnchor.constraint(equalTo: back.leadingAnchor), row.trailingAnchor.constraint(equalTo: back.trailingAnchor),
            row.topAnchor.constraint(equalTo: back.topAnchor), row.bottomAnchor.constraint(equalTo: back.bottomAnchor),
        ])

        let size = back.fittingSize, area = screen.visibleFrame
        let frame = CGRect(x: area.midX - size.width / 2, y: area.midY - size.height / 2, width: size.width, height: size.height)
        let new = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        new.contentView = back
        new.isOpaque = false
        new.backgroundColor = .clear
        new.level = .statusBar
        new.ignoresMouseEvents = true
        new.hidesOnDeactivate = false
        new.isReleasedWhenClosed = false
        new.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient]
        new.orderFrontRegardless()
        panel = new
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested,
                             userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])

        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) { [weak self] in
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.25
                new.animator().alphaValue = 0
            }, completionHandler: {
                new.orderOut(nil)
                if self?.panel === new { self?.panel = nil }
            })
        }
    }
}
