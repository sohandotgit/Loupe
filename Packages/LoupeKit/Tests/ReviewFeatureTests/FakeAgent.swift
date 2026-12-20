import AgentKit
import Foundation
import Synchronization

/// Answers with fixed events and records what it was asked.
final class FakeAgent: AgentProviding {
    let kind = AgentKind.claudeCode
    private let events: [AgentEvent]
    private let requests = Mutex<[AgentRequest]>([])
    /// Runs as each request starts, such as to "edit" files.
    private let onRun: @Sendable (AgentRequest) -> Void

    init(_ events: [AgentEvent], onRun: @escaping @Sendable (AgentRequest) -> Void = { _ in }) {
        self.events = events
        self.onRun = onRun
    }

    var received: [AgentRequest] { requests.withLock { $0 } }

    func run(_ request: AgentRequest) -> AsyncStream<AgentEvent> {
        requests.withLock { $0.append(request) }
        onRun(request)
        let events = events
        return AsyncStream { continuation in
            for event in events { continuation.yield(event) }
            continuation.finish()
        }
    }
}
