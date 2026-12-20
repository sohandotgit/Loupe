import Foundation

/// Everything that can stop an agent run, with messages a user can act on.
public enum AgentError: Error, Hashable, Sendable {
    /// The agent's command line tool isn't installed, or isn't where Pilcrow can find it.
    case notInstalled(AgentKind)
    /// The tool couldn't be started.
    case launchFailed(reason: String)
    /// The tool isn't signed in.
    case notSignedIn(AgentKind)
    /// The agent reported an error.
    case agentFailed(message: String)
    /// The tool stopped without finishing its answer.
    case exited(status: Int32, message: String)
}

extension AgentError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .notInstalled(let kind):
            "\(kind.displayName) isn’t installed. Install it, then ask again."
        case .launchFailed(let reason):
            "The agent couldn’t be started: \(reason)"
        case .notSignedIn(let kind):
            "\(kind.displayName) isn’t signed in. Run “\(kind.executableName)” in Terminal to sign in, then ask again."
        case .agentFailed(let message):
            message
        case .exited(let status, let message):
            message.isEmpty ? "The agent stopped unexpectedly (exit status \(status))." : message
        }
    }
}
