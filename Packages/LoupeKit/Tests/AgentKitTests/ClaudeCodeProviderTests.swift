import Foundation
import Testing

@testable import AgentKit

/// Serialized because each test starts a process, and on Linux a process started alongside another
/// can inherit the other's pipes and keep it from seeing the end of its input.
@Suite(.serialized)
struct ClaudeCodeProviderTests {
    /// Writes a fake `claude` that prints `output` and exits with `status`, and returns its folder.
    private func fakeClaude(output: String, status: Int32 = 0, stderr: String = "") throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let script = folder.appendingPathComponent("claude")
        let body = """
            #!/bin/sh
            cat > "\(folder.path)/stdin.txt"
            echo "$@" > "\(folder.path)/args.txt"
            cat <<'LOUPE'
            \(output)
            LOUPE
            printf '\(stderr)' >&2
            exit \(status)
            """
        try body.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return folder
    }

    private func provider(path: URL) -> ClaudeCodeProvider {
        ClaudeCodeProvider(
            environment: ["PATH": path.path + ":/usr/bin:/bin", "SHELL": "/nonexistent"], home: "/nonexistent")
    }

    private func collect(_ provider: ClaudeCodeProvider, _ request: AgentRequest) async -> [AgentEvent] {
        var events: [AgentEvent] = []
        for await event in provider.run(request) { events.append(event) }
        return events
    }

    @Test func streamsEventsAndSendsThePromptOnStandardInput() async throws {
        let folder = try fakeClaude(
            output: """
                {"type":"system","subtype":"init","session_id":"abc"}
                {"type":"assistant","message":{"content":[{"type":"text","text":"Hi"}]}}
                {"type":"result","subtype":"success","is_error":false,"result":"Hi","session_id":"abc"}
                """)
        let request = AgentRequest(prompt: "What does this do?", workingDirectory: folder, resumingSession: "old")
        let events = await collect(provider(path: folder), request)

        #expect(
            events == [
                .session(id: "abc"), .text("Hi"),
                .finished(AgentResult(text: "Hi", sessionID: "abc", costInDollars: nil)),
            ])
        let stdin = try String(contentsOf: folder.appendingPathComponent("stdin.txt"), encoding: .utf8)
        #expect(stdin == "What does this do?")
        let args = try String(contentsOf: folder.appendingPathComponent("args.txt"), encoding: .utf8)
        #expect(args.contains("--resume old"))
        #expect(args.contains("--output-format stream-json"))
    }

    @Test func explainsACrash() async throws {
        let folder = try fakeClaude(output: "", status: 2, stderr: "first\\nsomething broke")
        let events = await collect(provider(path: folder), AgentRequest(prompt: "q", workingDirectory: folder))
        #expect(events == [.failed(.exited(status: 2, message: "something broke"))])
    }

    @Test func saysWhenClaudeIsMissing() async throws {
        let empty = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let events = await collect(provider(path: empty), AgentRequest(prompt: "q", workingDirectory: empty))
        #expect(events == [.failed(.notInstalled(.claudeCode))])
    }

    @Test func searchPathPutsTheShellFirstWithoutRepeats() {
        let path = AgentEnvironment.searchPath(
            shellPath: "/a:/b", environment: ["PATH": "/b:/usr/bin"], home: "/Users/me")
        #expect(path.prefix(3) == ["/a", "/b", "/usr/bin"])
        #expect(path.contains("/Users/me/.local/bin"))
        #expect(Set(path).count == path.count)
    }
}
