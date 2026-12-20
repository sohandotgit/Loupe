import AgentKit
import DiffModel
import Foundation
import GitKit
import Observation

/// One question and answer, and the follow-ups after it.
public struct ReviewTurn: Identifiable, Hashable, Sendable {
    public enum Part: Hashable, Sendable {
        /// Part of the answer, in Markdown.
        case text(String)
        /// Something the agent looked at, such as "Read Sources/App.swift".
        case tool(String)
        /// A file the agent edited, such as "Edit Sources/App.swift".
        case edit(String)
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
    /// How the change this turn asked for ended, once it's settled.
    public internal(set) var changeOutcome: ChangeStage?

    /// The answer's text so far, without the tools used along the way.
    public var answer: String {
        parts.compactMap { if case .text(let text) = $0 { text } else { nil } }.joined(separator: "\n\n")
    }
}

/// A conversation with an agent about one selection: questions, or changes to the code.
///
/// The first message carries the selected code and its diff; follow-ups continue the agent's
/// session, so they need only the text. The run lives in a task owned here, so stopping or
/// discarding the thread stops the agent.
///
/// In a change thread each run edits the working tree. The thread records a checkpoint first,
/// then reads what changed once the agent stops, for the reviewer to commit, keep or reject; see
/// ``ChangeStage``. A follow-up while a change waits for review refines that same change.
@Observable
public final class ReviewThread: Identifiable {
    public enum Kind: Hashable, Sendable {
        case question
        case change
    }

    public let id = UUID()
    public let kind: Kind
    public let anchor: DiffAnchor
    public private(set) var turns: [ReviewTurn] = []
    /// Where the change is, in a change thread.
    public internal(set) var changeStage = ChangeStage.none {
        didSet {
            // Each settled change stays on the turn that asked for it, so earlier verdicts remain readable.
            if changeStage.isOutcome { updateLastTurn { $0.changeOutcome = changeStage } }
        }
    }
    /// The message the change is committed with, editable while it's reviewed.
    public var commitMessage = ""
    /// Why the last commit, keep or reject didn't work, while the change is still under review.
    public internal(set) var changeError: String?

    private let agent: any AgentProviding
    let repository: Repository
    let changes: any ChangeTracking
    /// Tells the window the working tree changed, so the diff is read again.
    let didChangeWorkingTree: () -> Void
    @ObservationIgnored private var sessionID: String?
    @ObservationIgnored var task: Task<Void, Never>?
    /// The working tree before the change under review, kept across refinements.
    @ObservationIgnored var checkpoint: Checkpoint?

    init(
        kind: Kind = .question, anchor: DiffAnchor, agent: any AgentProviding, repository: Repository,
        changes: any ChangeTracking, didChangeWorkingTree: @escaping () -> Void = {}
    ) {
        self.kind = kind
        self.anchor = anchor
        self.agent = agent
        self.repository = repository
        self.changes = changes
        self.didChangeWorkingTree = didChangeWorkingTree
    }

    private var workingDirectory: URL { repository.rootURL }

    isolated deinit {
        task?.cancel()
    }

    public var agentName: String { agent.kind.displayName }

    public var isRunning: Bool { turns.last?.state == .running }

    /// Whether the thread is busy with git or the agent, so nothing new can start.
    public var isBusy: Bool { isRunning || changeStage.isWorking }

    /// Sends `text`, as the opening message or as a follow-up.
    public func send(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !isBusy else { return }
        let prompt: String
        if turns.isEmpty {
            prompt =
                kind == .change
                ? AskPrompt.change(request: trimmed, anchor: anchor)
                : AskPrompt.opening(question: trimmed, anchor: anchor)
        } else {
            prompt = trimmed
        }
        turns.append(ReviewTurn(question: trimmed))
        changeError = nil
        if kind == .change, commitMessage.isEmpty || changeStage.isSettled { commitMessage = trimmed }
        task = Task { [weak self] in
            guard let self else { return }
            if self.kind == .change {
                guard await self.recordCheckpoint() else { return }
            }
            let request = AgentRequest(
                prompt: prompt, workingDirectory: self.workingDirectory, resumingSession: self.sessionID,
                access: self.kind == .change ? .editFiles : .readOnly)
            await self.run(request)
        }
    }

    private func run(_ request: AgentRequest) async {
        if kind == .change { changeStage = .editing }
        for await event in agent.run(request) {
            apply(event)
        }
        finishIfStillRunning()
        // Whatever the agent managed to edit is reviewed, even if it failed or was stopped halfway.
        // A stopped run's task is cancelled; ``stop()`` reads the change in a task of its own.
        if kind == .change, !Task.isCancelled { await readChange() }
    }

    /// Stops the agent; what it wrote so far stays, and in a change thread what it edited is shown.
    public func stop() {
        guard isRunning else { return }
        updateLastTurn { $0.state = .stopped }
        task?.cancel()
        task = nil
        if kind == .change {
            task = Task { [weak self] in await self?.readChange() }
        }
    }

    /// Waits for the current run, or the git work after it, for tests.
    func waitForAnswer() async {
        await task?.value
    }

    func updateLastTurn(_ change: (inout ReviewTurn) -> Void) {
        guard !turns.isEmpty else { return }
        change(&turns[turns.count - 1])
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
            let summary = describe(tool)
            updateLastTurn { $0.parts.append(tool.isEdit ? .edit(summary) : .tool(summary)) }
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

    /// A tool use with paths shown relative to the repository.
    private func describe(_ tool: AgentToolUse) -> String {
        guard let detail = tool.detail else { return tool.name }
        // The agent may report the repository through a symbolic link's target, such as /private/tmp.
        // On macOS, resolving symbolic links leaves /tmp alone while the agent reports /private/tmp.
        let paths = [workingDirectory.standardizedFileURL.path, workingDirectory.resolvingSymlinksInPath().path]
        let roots = Set(paths + paths.filter { !$0.hasPrefix("/private/") }.map { "/private" + $0 })
        for root in roots {
            if detail == root { return "\(tool.name) the repository" }
            if detail.hasPrefix(root + "/") { return "\(tool.name) \(detail.dropFirst(root.count + 1))" }
        }
        return "\(tool.name) \(detail)"
    }
}
