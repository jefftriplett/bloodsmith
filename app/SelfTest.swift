import AppKit
import ApplicationServices

/// `Bloodsmith --plan` prints where each action would put a sample window on
/// the real displays. It moves nothing and needs no permission.
func printPlan() -> Int32 {
    let displays = Displays.usable()
    for (i, d) in displays.enumerated() { print("display \(i): \(d)") }
    guard let first = displays.first else { return 1 }
    let window = CGRect(x: first.minX + 100, y: first.minY + 100, width: 800, height: 600)
    print("window: \(window)")
    for action in Action.allCases {
        guard let target = Core.plan(action, window: window, displays: displays) else {
            print("\(action): no plan")
            return 1
        }
        print("\(action): \(target)")
    }
    return 0
}

/// `Bloodsmith --selftest PID` moves the focused window of one given process
/// through every action, checks each result, then puts it back.
func selfTest(pid: pid_t) -> Int32 {
    guard AXIsProcessTrusted() else { print("no Accessibility access"); return 2 }
    guard let window = AXWindow.focused(pid: pid), let start = window.frame else { print("no window"); return 1 }
    let mover = WindowMover()
    var failures: Int32 = 0
    func check(_ name: String, _ want: CGRect?) {
        usleep(150_000)
        let got = window.frame
        let ok = got.flatMap { g in want.map { w in
            abs(g.minX - w.minX) <= 1 && abs(g.minY - w.minY) <= 1 && abs(g.width - w.width) <= 1 && abs(g.height - w.height) <= 1
        } } ?? false
        if !ok { failures += 1 }
        print("\(ok ? "ok  " : "FAIL") \(name) got=\(got.map { "\($0)" } ?? "nil") want=\(want.map { "\($0)" } ?? "nil")")
    }
    for action in Action.allCases {
        guard let before = window.frame else { return 1 }
        let want = Core.plan(action, window: before, displays: Displays.usable())
        mover.perform(action, on: window)
        check("\(action)", want)
        mover.undo(on: window)
        check("undo \(action)", before)
    }
    _ = window.setFrame(start)
    return failures == 0 ? 0 : 1
}
