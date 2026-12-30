import AppKit

let arguments = CommandLine.arguments
if arguments.contains("--version") {
    print("Bloodsmith \(Setup.version)")
    exit(0)
}
if arguments.contains("--doctor") { exit(doctor()) }
if let i = arguments.firstIndex(of: "--start-at-login") {
    exit(startAtLogin(i + 1 < arguments.count ? arguments[i + 1] : "status"))
}
if arguments.contains("--layout") { exit(printLayout()) }
if arguments.contains("--plan") { exit(printPlan()) }
if let i = arguments.firstIndex(of: "--check"), i + 1 < arguments.count {
    exit(checkConfig(URL(fileURLWithPath: arguments[i + 1])))
}
if let i = arguments.firstIndex(of: "--selftest"), i + 1 < arguments.count, let pid = pid_t(arguments[i + 1]) {
    exit(selfTest(pid: pid))
}
if let i = arguments.firstIndex(of: "--selftest-focus") {
    exit(selfTestFocus(pids: arguments[(i + 1)...].compactMap { pid_t($0) }))
}

// Instead of starting a second copy of the app.
if arguments.contains("--check") || arguments.contains("--selftest") {
    FileHandle.standardError.write(Data("usage: Bloodsmith --check FILE\n       Bloodsmith --selftest PID\n".utf8))
    exit(2)
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
