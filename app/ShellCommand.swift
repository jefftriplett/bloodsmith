import Foundation

/// Runs a command from the config's `[commands]` section.
enum ShellCommand {
    /// `done` runs on the main thread with whether it worked and its last line
    /// of output, or of errors when it failed.
    static func run(_ command: String, done: @escaping (_ worked: Bool, _ words: String) -> Void) {
        let shell = Process(), output = Pipe(), errors = Pipe()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", command]
        shell.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        // Apps get a bare PATH, without Homebrew.
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        shell.environment = environment
        shell.standardInput = FileHandle.nullDevice
        shell.standardOutput = output
        shell.standardError = errors
        do { try shell.run() } catch { return done(false, error.localizedDescription) }

        // Read both while it runs, so a chatty command cannot fill a pipe and hang.
        DispatchQueue.global().async {
            var problem = Data()
            let group = DispatchGroup()
            DispatchQueue.global().async(group: group) { problem = errors.fileHandleForReading.readDataToEndOfFile() }
            let text = output.fileHandleForReading.readDataToEndOfFile()
            group.wait()
            shell.waitUntilExit()
            let worked = shell.terminationStatus == 0
            let line = lastLine(worked ? text : problem)
            DispatchQueue.main.async { done(worked, line.isEmpty && !worked ? "exit code \(shell.terminationStatus)" : line) }
        }
    }

    private static func lastLine(_ data: Data) -> String {
        let lines = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline)
        let line = lines.last { !$0.allSatisfy(\.isWhitespace) } ?? ""
        return String(line.trimmingCharacters(in: .whitespaces).prefix(200))
    }
}
