/// A coding agent CLI that can answer questions about a diff or modify code.
public enum AgentKind: String, CaseIterable, Hashable, Sendable {
    case claudeCode
    case codex
    case opencode

    /// The name shown in onboarding and settings.
    public var displayName: String {
        switch self {
        case .claudeCode: "Claude Code"
        case .codex: "Codex"
        case .opencode: "opencode"
        }
    }

    /// The executable looked up on the user's `PATH`.
    public var executableName: String {
        switch self {
        case .claudeCode: "claude"
        case .codex: "codex"
        case .opencode: "opencode"
        }
    }
}
