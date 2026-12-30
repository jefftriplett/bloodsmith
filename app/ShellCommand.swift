import Foundation

/// Runs a command from the config's `[commands]` section.
enum ShellCommand {
    private static let queue = DispatchQueue(label: "com.jefftriplett.bloodsmith.commands")

    /// `done` runs on the main thread when the shell exits, with whether it
    /// worked and its last line of output, or of errors when it failed. What it
    /// left running in the background keeps running.
    static func run(_ command: String, done: @escaping (_ worked: Bool, _ words: String) -> Void) {
        let shell = Process(), output = Output(), errors = Output()
        shell.executableURL = URL(fileURLWithPath: "/bin/sh")
        shell.arguments = ["-c", command]
        shell.currentDirectoryURL = FileManager.default.homeDirectoryForCurrentUser
        // Apps get a bare PATH, without Homebrew.
        var environment = ProcessInfo.processInfo.environment
        environment["PATH"] = "/opt/homebrew/bin:/usr/local/bin:" + (environment["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin")
        shell.environment = environment
        shell.standardInput = FileHandle.nullDevice
        shell.standardOutput = output.pipe
        shell.standardError = errors.pipe
        shell.terminationHandler = { shell in
            queue.async {
                let worked = shell.terminationStatus == 0
                let line = lastLine((worked ? output : errors).rest())
                DispatchQueue.main.async { done(worked, line.isEmpty && !worked ? "exit code \(shell.terminationStatus)" : line) }
            }
        }
        do { try shell.run() } catch { return done(false, error.localizedDescription) }
        // Read both while it runs, so a chatty command cannot fill a pipe and hang.
        queue.async {
            output.start(on: queue)
            errors.start(on: queue)
        }
    }

    private static func lastLine(_ data: Data) -> String {
        let lines = String(decoding: data, as: UTF8.self).split(whereSeparator: \.isNewline)
        let line = lines.last { !$0.allSatisfy(\.isWhitespace) } ?? ""
        return String(line.trimmingCharacters(in: .whitespaces).prefix(200))
    }
}

/// The end of what a command prints. It reads until every process has closed the
/// pipe, since one left in the background would stop if nobody did, but holds no
/// thread while it waits. Only used on one queue once the command runs.
private final class Output {
    /// Also the most a pipe holds.
    private static let limit = 64 * 1024

    let pipe = Pipe()
    private var tail = Data()
    private var isClosed = false
    private var source: DispatchSourceRead?
    private var file: Int32 { pipe.fileHandleForReading.fileDescriptor }

    init() { _ = fcntl(file, F_SETFL, O_NONBLOCK) }

    /// The source keeps this alive until the pipe is closed.
    func start(on queue: DispatchQueue) {
        guard !isClosed else { return }
        let source = DispatchSource.makeReadSource(fileDescriptor: file, queue: queue)
        source.setEventHandler { _ = self.read() }
        source.setCancelHandler {
            self.source = nil
            try? self.pipe.fileHandleForReading.close()
        }
        self.source = source
        source.resume()
    }

    /// Everything printed until now, without waiting for more.
    func rest() -> Data {
        var count = 0
        // Not until it is empty: a process in the background can keep filling it.
        while count < Self.limit {
            let new = read()
            if new == 0 { break }
            count += new
        }
        return tail
    }

    /// How many bytes there were, or 0 when there are none now.
    private func read() -> Int {
        guard !isClosed else { return 0 }
        var bytes = [UInt8](repeating: 0, count: Self.limit)
        var count: Int
        repeat { count = Darwin.read(file, &bytes, bytes.count) } while count < 0 && errno == EINTR
        if count > 0 {
            tail = Data((tail + bytes[..<count]).suffix(Self.limit))
            return count
        }
        if count == 0 || errno != EAGAIN {
            isClosed = true
            // The source has to let go of the file before it is closed.
            if let source { source.cancel() } else { try? pipe.fileHandleForReading.close() }
        }
        return 0
    }
}
