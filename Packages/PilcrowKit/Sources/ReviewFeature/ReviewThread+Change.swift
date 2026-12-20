import Foundation
import GitKit

/// Recording, reading and settling the change in a change thread.
extension ReviewThread {
    /// Records the working tree before the agent edits it, unless a change waiting for review is
    /// being refined, which keeps its first checkpoint.
    ///
    /// - Returns: Whether the agent may start.
    func recordCheckpoint() async -> Bool {
        if checkpoint != nil, changeStage.pendingChange != nil { return true }
        changeStage = .recording
        do {
            checkpoint = try await changes.checkpoint(repository)
            return true
        } catch {
            changeStage = .none
            updateLastTurn {
                $0.state = .failed("Pilcrow couldn’t record the files before the change. \(error.localizedDescription)")
            }
            return false
        }
    }

    /// Reads what changed since the checkpoint, after the agent stops.
    func readChange() async {
        guard let checkpoint else { return }
        changeStage = .reading
        do {
            let change = try await changes.change(since: checkpoint)
            if change.isEmpty {
                self.checkpoint = nil
                changeStage = .unchanged
            } else {
                changeStage = .reviewing(change)
            }
        } catch {
            changeStage = .failed("Pilcrow couldn’t read what changed. \(error.localizedDescription)")
        }
        didChangeWorkingTree()
    }

    /// Commits the change under review with ``commitMessage``, and nothing else.
    public func commitChange() {
        guard let change = changeStage.pendingChange, !isRunning else { return }
        let message = commitMessage
        changeStage = .committing(change)
        changeError = nil
        task = Task { [weak self] in await self?.commit(change, message: message) }
    }

    /// Leaves the change in the working tree, uncommitted.
    public func keepChange() {
        guard changeStage.pendingChange != nil, !isRunning else { return }
        checkpoint = nil
        changeError = nil
        changeStage = .kept
    }

    /// Puts every file the change touched back as it was before the agent edited it.
    public func rejectChange() {
        guard let change = changeStage.pendingChange, !isRunning else { return }
        changeStage = .reverting(change)
        changeError = nil
        task = Task { [weak self] in await self?.revert(change) }
    }

    /// Reads the change under review again, after the reviewer may have edited its files elsewhere.
    public func refreshChange() {
        guard let change = changeStage.pendingChange, !isBusy else { return }
        task = Task { [weak self] in
            guard let self, let latest = try? await self.changes.change(since: change.checkpoint),
                self.changeStage == .reviewing(change)
            else { return }
            if latest.isEmpty {
                self.checkpoint = nil
                self.changeStage = .unchanged
            } else if latest != change {
                self.changeStage = .reviewing(latest)
            }
        }
    }

    private func commit(_ change: WorkingTreeChange, message: String) async {
        // Commit the files as they are now, in case the reviewer touched them up first.
        var latest = change
        do {
            latest = try await changes.change(since: change.checkpoint)
            if latest.isEmpty {
                checkpoint = nil
                changeStage = .unchanged
            } else {
                let hash = try await changes.commit(latest, message: message)
                checkpoint = nil
                changeStage = .committed(hash: hash)
            }
        } catch {
            changeStage = .reviewing(latest)
            changeError = error.localizedDescription
        }
        didChangeWorkingTree()
    }

    private func revert(_ change: WorkingTreeChange) async {
        var latest = change
        do {
            latest = try await changes.change(since: change.checkpoint)
            try await changes.revert(latest)
            checkpoint = nil
            changeStage = .reverted
        } catch {
            changeStage = .reviewing(latest)
            changeError = error.localizedDescription
        }
        didChangeWorkingTree()
    }
}
