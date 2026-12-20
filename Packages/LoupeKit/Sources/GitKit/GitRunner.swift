import DiffModel
import Foundation

/// Runs `git` as a child process and collects its output.
///
/// The blocking reads happen on a Dispatch queue, never on the Swift concurrency pool or the
/// main thread. Cancelling the calling task terminates the process.
struct GitRunner: Sendable {
    struct Output: Sendable {
        let status: Int32
        let stdout: Data
    }

    /// Settings that keep output stable whatever the user's git config says.
    static let configOverrides = [
        "-c", "core.quotePath=false",
        "-c", "color.ui=false",
        "-c", "diff.noprefix=false",
        "-c", "diff.mnemonicPrefix=false",
    ]

    let executableURL: URL
    let environment: [String: String]

    init(executableURL: URL, inheriting environment: [String: String]) {
        self.executableURL = executableURL
        var environment = environment
        // Read-only commands shouldn't take the index lock and block the user's own git.
        environment["GIT_OPTIONAL_LOCKS"] = "0"
        environment["GIT_TERMINAL_PROMPT"] = "0"
        for variable in ["GIT_DIR", "GIT_WORK_TREE", "GIT_INDEX_FILE", "GIT_PAGER", "GIT_EXTERNAL_DIFF"] {
            environment[variable] = nil
        }
        self.environment = environment
    }

    /// Runs `git <arguments>` in `directory`.
    ///
    /// - Parameters:
    ///   - successCodes: Exit statuses that count as success, such as `1` for a query that answers
    ///     "no" by exiting with 1.
    ///   - input: What the command reads on standard input, such as a patch to apply.
    ///   - environment: Variables to set for this command only, such as a temporary `GIT_INDEX_FILE`.
    func run(
        _ arguments: [String], in directory: URL, successCodes: Set<Int32> = [0], input: Data? = nil,
        environment: [String: String] = [:]
    ) async throws(GitError) -> Output {
        let handle = ProcessHandle()
        let result: Result<Output, GitError> = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                let job = Job(
                    runner: self, arguments: arguments, directory: directory, input: input,
                    extraEnvironment: environment, handle: handle)
                DispatchQueue.global(qos: .userInitiated).async {
                    continuation.resume(returning: job.run())
                }
            }
        } onCancel: {
            handle.cancel()
        }
        let output = try result.get()
        guard successCodes.contains(output.status) else {
            throw .commandFailed(
                command: arguments.first ?? "", status: output.status, message: handle.standardError)
        }
        return output
    }

    private struct Job: Sendable {
        let runner: GitRunner
        let arguments: [String]
        let directory: URL
        let input: Data?
        let extraEnvironment: [String: String]
        let handle: ProcessHandle

        /// Writes standard input from its own thread, so a large patch can't fill the pipe while git
        /// is still waiting for its output to be read.
        private static func feed(_ input: Data, to pipe: Pipe, in group: DispatchGroup) {
            let writer = pipe.fileHandleForWriting
            #if canImport(Darwin)
            // A write after git has exited must fail with an error, not end the app with SIGPIPE.
            _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
            #endif
            group.enter()
            DispatchQueue.global(qos: .utility).async {
                // Git may stop reading early, such as on a bad patch; its exit status says why.
                try? writer.write(contentsOf: input)
                try? writer.close()
                group.leave()
            }
        }

        func run() -> Result<Output, GitError> {
            let process = Process()
            process.executableURL = runner.executableURL
            process.arguments = GitRunner.configOverrides + arguments
            process.currentDirectoryURL = directory
            process.environment = runner.environment.merging(extraEnvironment) { _, new in new }
            let stdout = Pipe()
            let stderr = Pipe()
            let stdin = input.map { _ in Pipe() }
            process.standardOutput = stdout
            process.standardError = stderr
            process.standardInput = stdin ?? FileHandle.nullDevice

            guard handle.start(process) else { return .failure(.launchFailed(reason: "The task was cancelled.")) }
            do {
                try process.run()
            } catch {
                return .failure(.launchFailed(reason: error.localizedDescription))
            }

            // Drain stderr alongside stdout, or a chatty command fills one pipe and deadlocks.
            let errorReader = stderr.fileHandleForReading
            let errorData = DataBox()
            let group = DispatchGroup()
            group.enter()
            DispatchQueue.global(qos: .utility).async {
                errorData.store(errorReader.readDataToEndOfFile())
                group.leave()
            }
            if let stdin, let input { Self.feed(input, to: stdin, in: group) }
            let data = stdout.fileHandleForReading.readDataToEndOfFile()
            group.wait()
            process.waitUntilExit()

            let message = String(lossyUTF8: errorData.load())
                .trimmingCharacters(in: .whitespacesAndNewlines)
            handle.finish(standardError: message)
            return .success(Output(status: process.terminationStatus, stdout: data))
        }
    }
}

/// Shares a running process between the job and the task's cancellation handler.
///
/// `Process` isn't `Sendable`, so the handle guards it with a lock instead of a `Mutex`.
private final class ProcessHandle: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var isCancelled = false
    private var errorText = ""

    /// Records the process; returns `false` if the task was already cancelled.
    func start(_ process: Process) -> Bool {
        lock.withLock {
            guard !isCancelled else { return false }
            self.process = process
            return true
        }
    }

    func cancel() {
        lock.withLock {
            isCancelled = true
            if let process, process.isRunning { process.terminate() }
        }
    }

    func finish(standardError: String) {
        lock.withLock {
            process = nil
            errorText = standardError
        }
    }

    var standardError: String { lock.withLock { errorText } }
}

private final class DataBox: @unchecked Sendable {
    private let lock = NSLock()
    private var data = Data()

    func store(_ value: Data) { lock.withLock { data = value } }
    func load() -> Data { lock.withLock { data } }
}
