import AppKit
import ApplicationServices
import Security

/// One thing Bloodsmith needs, or that can get in its way.
struct SetupCheck: Equatable {
    enum Level: String {
        case ok = "ok"
        /// Worth knowing. Only shown in the full list.
        case note = "note"
        /// Works, but may misbehave. Also shown in the menu.
        case warning = "WARNING"
        /// Something does not work. Also changes the menu bar icon.
        case problem = "PROBLEM"
    }

    var level: Level
    var title: String
    var detail = ""
}

enum Setup {
    static let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "unknown"
    static let bundleID = "com.jefftriplett.bloodsmith"
    static let accessibilityPane = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!

    /// `unavailable` is nil when this process has not registered the shortcuts.
    /// `copies` is how many other copies of Bloodsmith may run.
    static func checks(configProblem: String?, unavailable: [String]?, missingApps: [String] = [], copies: Int = 0) -> [SetupCheck] {
        var checks = [accessibility()]
        if let configProblem {
            checks.append(SetupCheck(level: .problem, title: "The config has a mistake", detail: configProblem))
        } else {
            checks.append(SetupCheck(level: .ok, title: "The config is valid"))
        }
        if let unavailable {
            checks.append(unavailable.isEmpty
                ? SetupCheck(level: .ok, title: "All shortcuts are registered")
                : SetupCheck(level: .problem, title: "Some shortcuts could not be registered", detail: unavailable.joined(separator: ", ")))
        }
        if !missingApps.isEmpty {
            checks.append(SetupCheck(level: .warning, title: "Some apps were not found", detail: missingApps.joined(separator: ", ")))
        }
        if running("org.hammerspoon.Hammerspoon") > 0 {
            checks.append(SetupCheck(level: .warning, title: "Hammerspoon is running",
                                     detail: "If it uses the same shortcuts, each key press does both things."))
        }
        if running(bundleID) > copies {
            checks.append(SetupCheck(level: .warning, title: "Another copy of Bloodsmith is running",
                                     detail: "Both answer the shortcuts. Quit one of them."))
        }
        if isAdHocSigned() {
            checks.append(SetupCheck(level: .note, title: "This build is ad hoc signed",
                                     detail: "macOS may drop Accessibility access after each rebuild."))
        }
        return checks
    }

    private static func accessibility() -> SetupCheck {
        if AXIsProcessTrusted() { return SetupCheck(level: .ok, title: "Accessibility access is on") }
        return SetupCheck(level: .problem, title: "Accessibility access is off", detail: """
            Bloodsmith cannot move windows without it. Open Bloodsmith again and choose Fix Accessibility Access, then turn Bloodsmith on in System Settings. \
            If it already looks on there, that entry is from an older build, and the fix replaces it.
            """)
    }

    /// Removes only Bloodsmith's entry from the Accessibility list.
    static func clearAccessibilityEntry() -> Bool {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: "/usr/bin/tccutil")
        tool.arguments = ["reset", "Accessibility", bundleID]
        do { try tool.run() } catch { return false }
        tool.waitUntilExit()
        return tool.terminationStatus == 0
    }

    private static func running(_ id: String) -> Int {
        NSRunningApplication.runningApplications(withBundleIdentifier: id)
            .filter { $0.processIdentifier != getpid() && !$0.isTerminated }.count
    }

    private static func isAdHocSigned() -> Bool {
        var code: SecCode?
        var file: SecStaticCode?
        var info: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &file) == errSecSuccess, let file,
              SecCodeCopySigningInformation(file, [], &info) == errSecSuccess,
              let flags = (info as? [CFString: Any])?[kSecCodeInfoFlags] as? UInt32 else { return false }
        return SecCodeSignatureFlags(rawValue: flags).contains(.adhoc)
    }
}

/// `Bloodsmith --doctor` prints the setup checks. macOS gives a program started
/// from a terminal the terminal's Accessibility access, so `just doctor` starts
/// it with `open` to get the app's own answer.
func doctor() -> Int32 {
    var problem: String?
    var missingApps: [String] = []
    let hasOwn = FileManager.default.fileExists(atPath: Config.userFile.path)
    do { missingApps = AppToggle.missing(in: try Config.load(hasOwn ? Config.userFile : Config.defaultFile)) } catch { problem = "\(error)" }

    print("app: \(Bundle.main.bundlePath)")
    print("version: \(Setup.version)")
    print("config: \(hasOwn ? Config.userFile.path : "bundled default")")
    if getppid() != 1 { print("note: started from another program, so Accessibility may be that program's. Use `just doctor`.") }
    let checks = Setup.checks(configProblem: problem, unavailable: nil, missingApps: missingApps, copies: 1)
    for check in checks {
        print("\(check.level.rawValue): \(check.title)\(check.detail.isEmpty ? "" : ". \(check.detail)")")
    }
    return checks.contains { $0.level == .problem } ? 1 : 0
}
