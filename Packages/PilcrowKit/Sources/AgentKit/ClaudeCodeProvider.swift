import Foundation

/// Runs Claude Code in print mode and streams its JSON events.
///
/// Questions are read-only: the agent may read and search the repository, and every tool that
/// writes files or runs commands is turned off. Changes may also edit files in the repository,
/// which Claude Code accepts without asking; running commands stays off, so the agent can't commit.
public actor ClaudeCodeProvider: AgentProviding {
    /// Tools the agent may use to answer a question.
    static let readOnlyTools = ["Read", "Grep", "Glob"]
    /// Tools that edit files, added for a change.
    static let editingTools = ["Edit", "MultiEdit", "Write", "NotebookEdit"]
    /// Tools that run commands, start other agents or reach the network, always refused.
    static let commandTools = ["Bash", "WebFetch", "WebSearch", "Task"]

    public nonisolated let kind = AgentKind.claudeCode

    private let environment: [String: String]
    private let home: String
    private var resolved: (executable: URL, environment: [String: String])?

    public init(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        home: String = NSHomeDirectory()
    ) {
        self.environment = environment
        self.home = home
    }

    /// The command line arguments for a request; the prompt goes in on standard input.
    static func arguments(for request: AgentRequest) -> [String] {
        let allowed: [String]
        let refused: [String]
        switch request.access {
        case .readOnly:
            allowed = readOnlyTools
            refused = editingTools + commandTools
        case .editFiles:
            allowed = readOnlyTools + editingTools
            refused = commandTools
        }
        var arguments = [
            "--print", "--output-format", "stream-json", "--verbose", "--include-partial-messages",
            "--allowedTools", allowed.joined(separator: ","),
            "--disallowedTools", refused.joined(separator: ","),
        ]
        // Edits inside the working directory go through without a prompt nobody would see.
        if request.access == .editFiles { arguments += ["--permission-mode", "acceptEdits"] }
        if let session = request.resumingSession { arguments += ["--resume", session] }
        return arguments
    }

    public nonisolated func run(_ request: AgentRequest) -> AsyncStream<AgentEvent> {
        AsyncStream { continuation in
            let task = Task { await self.stream(request, into: continuation) }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    private func stream(_ request: AgentRequest, into continuation: AsyncStream<AgentEvent>.Continuation) async {
        guard let (executable, environment) = await resolve() else {
            continuation.yield(.failed(.notInstalled(kind)))
            continuation.finish()
            return
        }
        let process = LineStreamingProcess(
            executableURL: executable, arguments: Self.arguments(for: request), directory: request.workingDirectory,
            environment: environment)
        let parser = ParserBox()
        await withTaskCancellationHandler {
            await withCheckedContinuation { (done: CheckedContinuation<Void, Never>) in
                do {
                    try process.start(input: request.prompt) { line in
                        for event in parser.events(fromLine: line) { continuation.yield(event) }
                    } onExit: { exit in
                        if let failure = parser.failureAfterExit(exit) {
                            AgentLog.error("Claude Code exited with \(exit.status): \(exit.standardError)")
                            continuation.yield(.failed(failure))
                        }
                        continuation.finish()
                        done.resume()
                    }
                } catch {
                    continuation.yield(.failed(.launchFailed(reason: error.localizedDescription)))
                    continuation.finish()
                    done.resume()
                }
            }
        } onCancel: {
            process.terminate()
        }
    }

    /// Finds `claude` once, along with the environment it needs to run.
    private func resolve() async -> (URL, [String: String])? {
        if let resolved { return resolved }
        let shellPath = await AgentEnvironment.loginShellPath(environment: environment)
        let folders = AgentEnvironment.searchPath(shellPath: shellPath, environment: environment, home: home)
        guard let executable = AgentEnvironment.find(kind.executableName, in: folders) else {
            AgentLog.error("claude not found in \(folders.joined(separator: ":"))")
            return nil
        }
        var environment = environment
        environment["PATH"] = folders.joined(separator: ":")
        resolved = (executable, environment)
        return (executable, environment)
    }
}

/// The parser, shared between the output callback and the exit callback, which never overlap.
private final class ParserBox: @unchecked Sendable {
    private let lock = NSLock()
    private var parser = ClaudeStreamParser()

    func events(fromLine line: String) -> [AgentEvent] {
        lock.withLock { parser.events(fromLine: line) }
    }

    /// Why the run failed, if the agent ended without reporting a result or an error itself.
    func failureAfterExit(_ exit: LineStreamingProcess.Exit) -> AgentError? {
        lock.withLock {
            guard parser.result == nil, parser.errorMessage == nil else { return nil }
            if ClaudeStreamParser.isSignInProblem(exit.standardError) { return .notSignedIn(.claudeCode) }
            let lastLine = exit.standardError.split(separator: "\n").last.map(String.init) ?? ""
            return .exited(status: exit.status, message: lastLine)
        }
    }
}
