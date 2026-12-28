import AppKit
import ApplicationServices

/// `Bloodsmith --check FILE` reports what is wrong with a config.
func checkConfig(_ file: URL) -> Int32 {
    do {
        let config = try Config.load(file)
        print("ok: \(config.hotkeys.count) shortcuts")
        return 0
    } catch {
        print("\(file.path): \(error)")
        return 1
    }
}

private func currentConfig() -> Config? {
    let file = FileManager.default.fileExists(atPath: Config.userFile.path) ? Config.userFile : Config.defaultFile
    do { return try Config.load(file) } catch {
        print("\(file.path): \(error)")
        return nil
    }
}

/// `Bloodsmith --plan` prints where each hotkey would put a sample window on
/// the real displays. It moves nothing and needs no permission.
func printPlan() -> Int32 {
    guard let config = currentConfig() else { return 1 }
    let displays = Display.all()
    for display in displays {
        let name = display.screen.localizedName, size = display.resolution, (grid, rule) = config.grid(for: display)
        print("\(name): \(size.w)x\(size.h), grid \(grid.cols)x\(grid.rows) \(rule.words), usable \(display.area)")
    }
    guard let first = displays.first?.area else { return 1 }
    let window = CGRect(x: first.minX + 100, y: first.minY + 100, width: 800, height: 600)
    print("window: \(window)")
    for hotkey in config.hotkeys {
        let targets = hotkey.steps.indices.compactMap { WindowMover.target(hotkey, step: $0, window: window, config: config) }
        print("\(hotkey.keys) = \(hotkey.title): \(targets.isEmpty ? "-" : targets.map { "\($0)" }.joined(separator: ", then "))")
    }
    return 0
}

/// `Bloodsmith --selftest PID` moves a window of one given process
/// through every hotkey, checks each result, then puts it back.
func selfTest(pid: pid_t) -> Int32 {
    guard AXIsProcessTrusted() else { print("no Accessibility access"); return 2 }
    guard let config = currentConfig() else { return 1 }
    /// Asks every 10 ms, for up to `seconds`, until there is an answer.
    func wait<T>(_ seconds: Double, for answer: () -> T?) -> T? {
        let end = Date(timeIntervalSinceNow: seconds)
        while true {
            if let found = answer() { return found }
            if Date() > end { return nil }
            usleep(10_000)
        }
    }
    // The process may still be starting.
    guard let window = wait(10, for: { AXWindow.focused(pid: pid) ?? AXWindow.all(pid: pid).first }),
          let start = window.frame else { print("no window"); return 1 }
    let mover = WindowMover()
    var failures: Int32 = 0
    func check(_ name: String, _ want: CGRect) {
        // A window can refuse to be that small, but must then stay on the display.
        func fits(_ got: CGRect) -> Bool {
            let size = CGSize(width: max(got.width, want.width), height: max(got.height, want.height))
            let want = WindowMover.settled(CGRect(origin: want.origin, size: size), target: want, config: config) ?? want
            return abs(got.minX - want.minX) <= 1 && abs(got.minY - want.minY) <= 1
                && abs(got.width - want.width) <= 1 && abs(got.height - want.height) <= 1
        }
        let ok = wait(1, for: { window.frame.flatMap { fits($0) ? true : nil } }) ?? false
        let got = window.frame ?? .null
        if !ok { failures += 1 }
        print("\(ok ? "ok  " : "FAIL") \(name) got=\(got) want=\(want)")
    }
    for hotkey in config.hotkeys {
        guard let before = window.frame else { return 1 }
        guard let want = WindowMover.target(hotkey, window: before, config: config) else { continue }
        mover.perform(hotkey, on: window, config: config)
        check(hotkey.title, want)
        mover.undo(on: window)
        check("undo \(hotkey.title)", before)
        guard !hotkey.cycle.isEmpty else { continue }
        // Every region in turn, the first one again, and the first after an undo.
        for step in Array(hotkey.steps.indices) + [0] {
            guard let want = WindowMover.target(hotkey, step: step, window: before, config: config) else { return 1 }
            mover.perform(hotkey, on: window, config: config)
            check("\(hotkey.title) #\(step + 1)", want)
        }
        _ = window.setFrame(before)
        mover.perform(hotkey, on: window, config: config)
        check("\(hotkey.title) after a move by hand", want)
        _ = window.setFrame(before)
    }
    // The loop above left `start` as the first frame this mover saw.
    let moves = config.hotkeys.filter { WindowMover.target($0, window: start, config: config) != nil }
    for hotkey in moves.prefix(3) { mover.perform(hotkey, on: window, config: config) }
    if !moves.isEmpty {
        mover.restore(window)
        check("restore", start)
    }
    _ = window.setFrame(start)
    return failures == 0 ? 0 : 1
}
