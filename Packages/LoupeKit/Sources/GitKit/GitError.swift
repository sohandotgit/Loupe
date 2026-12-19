import Foundation

/// Everything that can go wrong talking to git, with messages a user can act on.
public enum GitError: Error, Equatable, Sendable {
    /// No `git` executable was found.
    case gitNotFound
    /// The folder isn't inside a git repository.
    case notARepository(path: String)
    /// The `git` process couldn't be started.
    case launchFailed(reason: String)
    /// Git ran and reported an error.
    case commandFailed(command: String, status: Int32, message: String)
}

extension GitError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .gitNotFound:
            "Git isn’t installed. Install the Xcode Command Line Tools with “xcode-select --install”, then try again."
        case .notARepository(let path):
            "“\((path as NSString).lastPathComponent)” isn’t a Git repository. Choose a folder that contains one."
        case .launchFailed(let reason):
            "Git couldn’t be started: \(reason)"
        case .commandFailed(let command, _, let message):
            message.isEmpty ? "“git \(command)” failed." : "“git \(command)” failed: \(message)"
        }
    }
}
