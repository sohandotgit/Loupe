import AgentKit
import DiffModel
import Foundation
import Observation

/// One question and answer, and the follow-ups after it.
public struct ReviewTurn: Identifiable, Hashable, Sendable {
    public enum Part: Hashable, Sendable {
        /// Part of the answer, in Markdown.
        case text(String)
        /// Something the agent looked at, such as "Read Sources/App.swift".
        case tool(String)
    }

    public enum State: Hashable, Sendable {
        case running
        case finished
        case failed(String)
        case stopped
    }

    public let id = UUID()
    public let question: String
    public internal(set) var parts: [Part] = []
    public internal(set) var state = State.running

    /// The answer's text so far, without the tools used along the way.
    public var answer: String {
        parts.compactMap { if case .text(let text) = $0 { text } else { nil } }.joined(separator: "\n\n")
    }
}

/// A conversation with an agent about one selection.
///
/// The first question carries the selected code and its diff; follow-ups continue the agent's
/// session, so they need only the question. The run lives in a task owned here, so stopping or
/// discarding the thread stops the agent.
@Observable
public final class ReviewThread: Identifiable {
    public let id = UUID()
    public let anchor: DiffAnchor
    public private(set) var turns: [ReviewTurn] = []

    private let agent: any AgentProviding
    private let workingDirectory: URL
    @ObservationIgnored private var sessionID: String?
    @ObservationIgnored private var task: Task<Void, Never>?

    init(anchor: DiffAnchor, agent: any AgentProviding, workingDirectory: URL) {
        self.anchor = anchor
        self.agent = agent
        self.workingDirectory = workingDirectory
    }

    isolated deinit {
        task?.cancel()
    }

    public var agentName: String { agent.kind.displayName }

    public var isRunning: Bool { turns.last?.state == .running }

    /// Asks `question`, as the opening question or as a follow-up.
    public func send(_ question: String) {
        let trimmed = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isRunning else { return }
        let prompt = turns.isEmpty ? AskPrompt.opening(question: trimmed, anchor: anchor) : trimmed
        turns.append(ReviewTurn(question: trimmed))
        let request = AgentRequest(prompt: prompt, workingDirectory: workingDirectory, resumingSession: sessionID)
        let stream = agent.run(request)
        task = Task { [weak self] in
            for await event in stream {
                guard let self else { return }
                self.apply(event)
            }
            self?.finishIfStillRunning()
        }
    }

    /// Stops the agent; what it wrote so far stays.
    public func stop() {
        guard isRunning else { return }
        task?.cancel()
        task = nil
        updateLastTurn { $0.state = .stopped }
    }

    /// Waits for the current run, for tests.
    func waitForAnswer() async {
        await task?.value
    }

    private func apply(_ event: AgentEvent) {
        guard isRunning else { return }
        switch event {
        case .session(let id):
            sessionID = id
        case .textDelta(let text):
            updateLastTurn { turn in
                if case .text(let previous)? = turn.parts.last {
                    turn.parts[turn.parts.count - 1] = .text(previous + text)
                } else {
                    turn.parts.append(.text(text))
                }
            }
        case .text(let text):
            updateLastTurn { $0.parts.append(.text(text)) }
        case .toolUse(let tool):
            updateLastTurn { $0.parts.append(.tool(describe(tool))) }
        case .finished(let result):
            if let id = result.sessionID { sessionID = id }
            updateLastTurn { turn in
                if turn.answer.isEmpty, !result.text.isEmpty { turn.parts.append(.text(result.text)) }
                turn.state = .finished
            }
        case .failed(let error):
            updateLastTurn { $0.state = .failed(error.localizedDescription) }
        }
    }

    private func finishIfStillRunning() {
        guard isRunning else { return }
        updateLastTurn { $0.state = .failed("The agent stopped without answering.") }
    }

    private func updateLastTurn(_ change: (inout ReviewTurn) -> Void) {
        guard !turns.isEmpty else { return }
        change(&turns[turns.count - 1])
    }

    /// A tool use with paths shown relative to the repository.
    private func describe(_ tool: AgentToolUse) -> String {
        guard let detail = tool.detail else { return tool.name }
        // The agent may report the repository through a symbolic link's target, such as /private/tmp.
        let roots = Set([workingDirectory.standardizedFileURL.path, workingDirectory.resolvingSymlinksInPath().path])
        for root in roots {
            if detail == root { return "\(tool.name) the repository" }
            if detail.hasPrefix(root + "/") { return "\(tool.name) \(detail.dropFirst(root.count + 1))" }
        }
        return "\(tool.name) \(detail)"
    }
}
