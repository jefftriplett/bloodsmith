import AppKit

/// Bringing an app to the front, or hiding it when it is already there.
enum AppToggle {
    /// Find an app by bundle ID, such as "us.zoom.xos", or by its name in Finder.
    static func find(_ name: String) -> URL? {
        if name.contains("."), !name.contains(" "),
           let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: name) { return url }
        let folders = ["/Applications", NSHomeDirectory() + "/Applications", "/System/Applications",
                       "/Applications/Utilities", "/System/Applications/Utilities", "/System/Library/CoreServices"]
        for folder in folders {
            let url = URL(fileURLWithPath: folder).appendingPathComponent(name + ".app")
            if FileManager.default.fileExists(atPath: url.path) { return url }
        }
        // An app kept somewhere else can still be found while it runs.
        return NSWorkspace.shared.runningApplications.first {
            $0.activationPolicy == .regular && $0.localizedName?.caseInsensitiveCompare(name) == .orderedSame
        }?.bundleURL
    }

    static func missing(in config: Config) -> [String] {
        let names = config.hotkeys.filter { $0.command == .app }.map(\.title) + config.layouts.flatMap(\.places).map(\.app)
        var seen: Set<String> = []
        return names.filter { seen.insert($0).inserted && find($0) == nil }
    }

    /// False when there is no such app. `failed` runs later if it does not open.
    static func toggle(_ name: String, failed: @escaping (String) -> Void) -> Bool {
        guard let url = find(name) else { return false }
        if let front = NSWorkspace.shared.frontmostApplication, let id = front.bundleIdentifier,
           id == Bundle(url: url)?.bundleIdentifier, hasWindow(front) {
            if !front.hide() {
                AXUIElementSetAttributeValue(AXUIElementCreateApplication(front.processIdentifier),
                                             kAXHiddenAttribute as CFString, kCFBooleanTrue)
            }
            return true
        }
        // Opening also starts the app, unhides it, or gives it a window when it has none.
        let options = NSWorkspace.OpenConfiguration()
        options.activates = true
        NSWorkspace.shared.openApplication(at: url, configuration: options) { _, error in
            guard let error else { return }
            DispatchQueue.main.async { failed(error.localizedDescription) }
        }
        return true
    }

    /// Without Accessibility access there is no way to tell, so assume it has one.
    private static func hasWindow(_ app: NSRunningApplication) -> Bool {
        !AXIsProcessTrusted() || AXWindow.focused(pid: app.processIdentifier) != nil
    }
}
