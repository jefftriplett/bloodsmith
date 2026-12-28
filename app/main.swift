import AppKit

let arguments = CommandLine.arguments
if arguments.contains("--plan") { exit(printPlan()) }
if let i = arguments.firstIndex(of: "--check"), i + 1 < arguments.count {
    exit(checkConfig(URL(fileURLWithPath: arguments[i + 1])))
}
if let i = arguments.firstIndex(of: "--selftest"), i + 1 < arguments.count, let pid = pid_t(arguments[i + 1]) {
    exit(selfTest(pid: pid))
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
