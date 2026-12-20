import GitKit

/// Where a change thread's latest change is, from recording the working tree to the reviewer's verdict.
///
/// Only one change may be open in a window at a time, so two agents never edit the same working
/// tree and each change's diff holds only its own edits.
public enum ChangeStage: Equatable, Sendable {
    /// No change yet, or a question thread.
    case none
    /// Recording the working tree before the agent edits it.
    case recording
    /// The agent is editing files.
    case editing
    /// Reading what the agent changed.
    case reading
    /// The change waits for the reviewer to commit, keep or reject it.
    case reviewing(WorkingTreeChange)
    case committing(WorkingTreeChange)
    case reverting(WorkingTreeChange)
    /// The agent finished without changing any file.
    case unchanged
    case committed(hash: String)
    /// The reviewer kept the change in the working tree, uncommitted.
    case kept
    /// The reviewer rejected the change and the files are back as they were.
    case reverted
    /// Git couldn't record or read the change.
    case failed(String)

    /// Whether git or the agent is at work.
    public var isWorking: Bool {
        switch self {
        case .recording, .editing, .reading, .committing, .reverting: true
        default: false
        }
    }

    /// Whether the change is still in progress or waiting for a verdict, which blocks starting another.
    public var isOpen: Bool {
        if case .reviewing = self { return true }
        return isWorking
    }

    /// Whether this is how a change ended, as opposed to work in progress or no change at all.
    public var isOutcome: Bool {
        switch self {
        case .unchanged, .committed, .kept, .reverted, .failed: true
        default: false
        }
    }

    /// Whether the last change is settled, so a follow-up starts a new one.
    public var isSettled: Bool { !isOpen }

    /// The change waiting for review.
    public var pendingChange: WorkingTreeChange? {
        if case .reviewing(let change) = self { change } else { nil }
    }
}
