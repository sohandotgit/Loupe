import Foundation

/// Runs a command line tool and hands back its standard output one line at a time.
///
/// Reads happen on Dispatch's own threads through readability handlers, never on the Swift
/// concurrency pool or the main thread. ``terminate()`` stops the tool.
final class LineStreamingProcess: @unchecked Sendable {
    struct Exit: Sendable {
        let status: Int32
        /// The end of standard error, for explaining a failure.
        let standardError: String
    }

    /// Longest stretch of standard error kept for messages.
    private static let errorTailLimit = 4000

    private let lock = NSLock()
    private let process = Process()
    private var pending = Data()
    private var errorTail = Data()
    private var isTerminated = false

    init(executableURL: URL, arguments: [String], directory: URL, environment: [String: String]) {
        process.executableURL = executableURL
        process.arguments = arguments
        process.currentDirectoryURL = directory
        process.environment = environment
    }

    /// Starts the tool, feeding it `input` on standard input.
    ///
    /// `onLine` is called for each line of output, in order, then `onExit` once the tool ends.
    func start(
        input: String, onLine: @escaping @Sendable (String) -> Void, onExit: @escaping @Sendable (Exit) -> Void
    ) throws {
        if lock.withLock({ isTerminated }) { throw CancellationError() }
        let stdin = Pipe()
        process.standardInput = stdin
        let outputDone = readOutput(onLine: onLine)
        process.terminationHandler = { [weak self] process in
            outputDone.notify(queue: .global(qos: .userInitiated)) {
                onExit(Exit(status: process.terminationStatus, standardError: self?.errorText() ?? ""))
            }
        }

        try process.run()
        let writer = stdin.fileHandleForWriting
        DispatchQueue.global(qos: .userInitiated).async {
            try? writer.write(contentsOf: Data(input.utf8))
            try? writer.close()
        }
    }

    /// Connects standard output and error, and returns a group that's done once both have closed.
    private func readOutput(onLine: @escaping @Sendable (String) -> Void) -> DispatchGroup {
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        let outputDone = DispatchGroup()
        outputDone.enter()
        outputDone.enter()
        stdout.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            guard let self else { return }
            if data.isEmpty {
                handle.readabilityHandler = nil
                if let last = self.takeRemainder() { onLine(last) }
                outputDone.leave()
            } else {
                for line in self.appendOutput(data) { onLine(line) }
            }
        }
        stderr.fileHandleForReading.readabilityHandler = { [weak self] handle in
            let data = handle.availableData
            if data.isEmpty {
                handle.readabilityHandler = nil
                outputDone.leave()
            } else {
                self?.appendError(data)
            }
        }
        return outputDone
    }

    func terminate() {
        lock.withLock {
            guard !isTerminated else { return }
            isTerminated = true
            if process.isRunning { process.terminate() }
        }
    }

    private func appendOutput(_ data: Data) -> [String] {
        lock.withLock {
            pending.append(data)
            var lines: [String] = []
            while let newline = pending.firstIndex(of: UInt8(ascii: "\n")) {
                let line = pending[pending.startIndex..<newline]
                lines.append(String(bytes: line, encoding: .utf8) ?? "")
                pending.removeSubrange(pending.startIndex...newline)
            }
            return lines
        }
    }

    private func takeRemainder() -> String? {
        lock.withLock {
            defer { pending.removeAll() }
            return pending.isEmpty ? nil : String(bytes: pending, encoding: .utf8) ?? ""
        }
    }

    private func appendError(_ data: Data) {
        lock.withLock {
            errorTail.append(data)
            if errorTail.count > Self.errorTailLimit { errorTail = errorTail.suffix(Self.errorTailLimit) }
        }
    }

    private func errorText() -> String {
        lock.withLock {
            (String(bytes: errorTail, encoding: .utf8) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }
}
