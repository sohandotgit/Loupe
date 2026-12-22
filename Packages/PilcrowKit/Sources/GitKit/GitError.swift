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
    /// A change can't be committed without uncommitted lines it builds on.
    case changeBuildsOnUncommittedWork
    /// A change is empty, so there's nothing to commit.
    case nothingToCommit
    /// A file couldn't be put back the way it was.
    case couldNotRestore(path: String, reason: String)
    /// A file changed after the diff was read, so an edit to it would overwrite something.
    case fileChangedOnDisk(path: String)
    /// A file isn't UTF-8 text, so it can't be edited here.
    case notText(path: String)
    /// A file couldn't be read or written.
    case couldNotWrite(path: String, reason: String)
    /// A file in the working tree couldn't be read.
    case couldNotRead(path: String, reason: String)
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
        case .changeBuildsOnUncommittedWork:
            "This change edits lines that aren’t committed yet, so it can’t be committed on its own. "
                + "Keep it in the working tree instead."
        case .nothingToCommit:
            "The agent didn’t change any files, so there’s nothing to commit."
        case .couldNotRestore(let path, let reason):
            "“\(path)” couldn’t be put back: \(reason)"
        case .fileChangedOnDisk(let path):
            "“\((path as NSString).lastPathComponent)” changed since the diff was read. Refresh, then edit it again."
        case .notText(let path):
            "“\((path as NSString).lastPathComponent)” isn’t UTF-8 text, so it can’t be edited here."
        case .couldNotWrite(let path, let reason):
            "“\((path as NSString).lastPathComponent)” couldn’t be saved: \(reason)"
        case .couldNotRead(let path, let reason):
            "“\((path as NSString).lastPathComponent)” couldn’t be read: \(reason)"
        }
    }
}
