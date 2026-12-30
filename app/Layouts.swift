import AppKit

/// Putting every app's windows in their places, and writing down where they are.
enum Layouts {
    /// Returns how many windows are in place. Apps that are not running, and
    /// minimized windows, are left alone.
    static func apply(_ layout: Config.Layout, with mover: WindowMover, config: Config) -> Int {
        layout.places.reduce(0) { count, place in
            count + processes(of: place.app).reduce(0) { $0 + apply(place, pid: $1, with: mover, config: config) }
        }
    }

    static func apply(_ place: Config.Layout.Place, pid: pid_t, with mover: WindowMover, config: Config) -> Int {
        windows(pid: pid).filter { window in
            guard let now = window.frame, let target = target(place, window: now, config: config) else { return false }
            // Undo should go back to before the layout, not to the same place.
            return FocusDirection.near(now, target) || mover.fit(window, to: target, config: config)
        }.count
    }

    /// A display that is not connected leaves the window on the one it is on.
    static func target(_ place: Config.Layout.Place, window: CGRect, config: Config) -> CGRect? {
        let displays = Display.all()
        guard !displays.isEmpty else { return nil }
        let display = Display.named(place.display, in: displays) ?? displays[Core.display(for: window, in: displays.map(\.area))]
        return Core.place(place.part.rect, on: display.area, margin: config.margin, gap: config.gap)
    }

    static func windows(pid: pid_t) -> [AXWindow] {
        AXWindow.all(pid: pid).filter { $0.isStandard && !$0.isMinimized }
    }

    static func processes(of app: String) -> [pid_t] {
        guard let url = AppToggle.find(app), let id = Bundle(url: url)?.bundleIdentifier else { return [] }
        return NSRunningApplication.runningApplications(withBundleIdentifier: id).map(\.processIdentifier)
    }

    /// The front window of each app on this Space, as a `[layouts]` section.
    /// Nil when there are none.
    static func current(_ config: Config) -> String? {
        let displays = Display.all()
        guard !displays.isEmpty else { return nil }
        var lines: [String] = [], seen: Set<String> = []
        for candidate in FocusDirection.onScreen() {
            guard let app = NSRunningApplication(processIdentifier: candidate.pid), app.activationPolicy == .regular,
                  let name = name(of: app), !seen.contains(name),
                  windows(pid: candidate.pid).contains(where: { $0.frame.map { FocusDirection.near($0, candidate.frame) } ?? false }) else { continue }
            seen.insert(name)
            let display = displays[Core.display(for: candidate.frame, in: displays.map(\.area))]
            lines.append("\(quoted(name)) = { region = \(region(candidate.frame, on: display.area, config: config)), display = \(quoted(display.screen.localizedName)) }")
        }
        return lines.isEmpty ? nil : "[layouts.NAME]\n" + lines.joined(separator: "\n") + "\n"
    }

    /// What `AppToggle.find` finds this very app by.
    private static func name(of app: NSRunningApplication) -> String? {
        guard let url = app.bundleURL else { return nil }
        let name = url.deletingPathExtension().lastPathComponent
        return AppToggle.find(name)?.standardizedFileURL == url.standardizedFileURL ? name : app.bundleIdentifier
    }

    /// A region's name if the window is in one, else its place in numbers.
    private static func region(_ frame: CGRect, on area: CGRect, config: Config) -> String {
        if let named = config.regions.first(where: {
            Core.place($0.part.rect, on: area, margin: config.margin, gap: config.gap).map { FocusDirection.near($0, frame) } ?? false
        }) { return quoted(named.name) }
        func part(_ value: Double, _ low: Double, _ high: Double) -> Double { (min(max(value, low), high) * 10_000).rounded() / 10_000 }
        let place = Core.region(frame, on: area, margin: config.margin, gap: config.gap) ?? CGRect(x: 0, y: 0, width: 1, height: 1)
        let x = part(place.minX, 0, 0.99), y = part(place.minY, 0, 0.99)
        let w = part(place.width, 0.01, 1 - x), h = part(place.height, 0.01, 1 - y)
        return "{ x = \(x), y = \(y), w = \(w), h = \(h) }"
    }

    private static func quoted(_ text: String) -> String {
        "\"" + text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"") + "\""
    }
}
