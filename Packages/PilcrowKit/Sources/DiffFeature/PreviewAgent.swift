import AgentKit

/// An agent for SwiftUI previews that answers every question the same way.
struct PreviewAgent: AgentProviding {
    let kind = AgentKind.claudeCode

    func run(_: AgentRequest) -> AsyncStream<AgentEvent> {
        AsyncStream { continuation in
            continuation.yield(.toolUse(AgentToolUse(name: "Read", detail: "Sources/Orbit/Sync.swift")))
            continuation.yield(.textDelta("It retries with **exponential backoff**, capped at `maxDelay`."))
            continuation.yield(.finished(AgentResult(text: "", sessionID: "preview", costInDollars: nil)))
            continuation.finish()
        }
    }
}
