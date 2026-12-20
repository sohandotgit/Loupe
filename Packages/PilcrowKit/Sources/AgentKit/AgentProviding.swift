import Foundation

/// A coding agent that can answer a question about code in a repository, or change it.
///
/// Each agent CLI has its own adapter that maps its output to ``AgentEvent``s, so features never
/// see a CLI's own format.
public protocol AgentProviding: Sendable {
    var kind: AgentKind { get }

    /// Starts a run and streams what the agent does, ending with ``AgentEvent/finished(_:)`` or
    /// ``AgentEvent/failed(_:)``.
    ///
    /// Cancelling the task that iterates the stream, or dropping the stream, stops the agent.
    func run(_ request: AgentRequest) -> AsyncStream<AgentEvent>
}

/// One message to an agent.
public struct AgentRequest: Hashable, Sendable {
    public let prompt: String
    /// The repository the agent works in.
    public let workingDirectory: URL
    /// The session to continue, so a follow-up keeps the earlier conversation.
    public let resumingSession: String?
    /// What the agent may do to the repository.
    public let access: AgentAccess

    public init(
        prompt: String, workingDirectory: URL, resumingSession: String? = nil, access: AgentAccess = .readOnly
    ) {
        self.prompt = prompt
        self.workingDirectory = workingDirectory
        self.resumingSession = resumingSession
        self.access = access
    }
}

/// What an agent may do during a run.
///
/// Neither level lets an agent run commands, so it can never commit, push or reach the network:
/// Pilcrow makes the commit itself, with the user's identity.
public enum AgentAccess: Hashable, Sendable {
    /// Read and search files only, to answer a question.
    case readOnly
    /// Read files and edit them in the working tree, to make a change.
    case editFiles
}

/// Something an agent did during a run.
public enum AgentEvent: Hashable, Sendable {
    /// The agent's session, for follow-ups.
    case session(id: String)
    /// More of the answer, as it is written.
    case textDelta(String)
    /// A whole block of the answer, from agents or versions that don't stream partial text.
    case text(String)
    /// The agent used a tool, such as reading a file.
    case toolUse(AgentToolUse)
    /// The run ended.
    case finished(AgentResult)
    /// The run couldn't finish.
    case failed(AgentError)
}

/// A tool the agent used, described for people.
public struct AgentToolUse: Hashable, Sendable {
    /// Tools that write files, as Claude Code names them.
    static let editingToolNames: Set<String> = ["Edit", "MultiEdit", "Write", "NotebookEdit"]

    /// The tool's name, such as `Read`.
    public let name: String
    /// What it worked on, such as a file path or a search pattern.
    public let detail: String?

    public init(name: String, detail: String?) {
        self.name = name
        self.detail = detail
    }

    /// Whether the tool changed a file rather than read one.
    public var isEdit: Bool { Self.editingToolNames.contains(name) }

    /// A short line such as "Read Sources/App.swift".
    public var summary: String {
        detail.map { "\(name) \($0)" } ?? name
    }
}

/// How a run ended.
public struct AgentResult: Hashable, Sendable {
    /// The final answer, as the agent reports it.
    public let text: String
    public let sessionID: String?
    public let costInDollars: Double?

    public init(text: String, sessionID: String?, costInDollars: Double?) {
        self.text = text
        self.sessionID = sessionID
        self.costInDollars = costInDollars
    }
}
