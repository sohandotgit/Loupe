import AgentKit
import Foundation
import Synchronization

/// Answers with fixed events and records what it was asked.
final class FakeAgent: AgentProviding {
    let kind = AgentKind.claudeCode
    private let events: [AgentEvent]
    private let requests = Mutex<[AgentRequest]>([])

    init(_ events: [AgentEvent]) {
        self.events = events
    }

    var received: [AgentRequest] { requests.withLock { $0 } }

    func run(_ request: AgentRequest) -> AsyncStream<AgentEvent> {
        requests.withLock { $0.append(request) }
        let events = events
        return AsyncStream { continuation in
            for event in events { continuation.yield(event) }
            continuation.finish()
        }
    }
}
