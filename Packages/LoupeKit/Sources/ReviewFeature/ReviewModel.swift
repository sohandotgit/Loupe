import AgentKit
import DiffModel
import DiffTextView
import Foundation
import Observation

/// Review state for one window: what's selected in the diff, the question being written, and the threads.
@Observable
public final class ReviewModel {
    /// What the reviewer selected in the diff on screen.
    public private(set) var selection: DiffSelection?
    /// Whether the reviewer is still dragging out ``selection``.
    public private(set) var isSelecting = false
    /// Whether the ask box is open under the selection.
    public private(set) var isComposing = false
    /// The question being written in the ask box.
    public var draft = ""
    /// Conversations, oldest first.
    public private(set) var threads: [ReviewThread] = []

    private let agent: any AgentProviding
    @ObservationIgnored private var repositoryURL: URL?

    public init(agent: any AgentProviding) {
        self.agent = agent
    }

    public var agentName: String { agent.kind.displayName }

    /// What floats next to the selection: the ask box under it, the action bar over selected text, or nothing.
    public var accessoryPlacement: DiffAccessoryPlacement? {
        guard let selection, !isSelecting, !selection.isEmpty else { return nil }
        if isComposing { return .belowSelection }
        return selection.granularity == .text ? .aboveSelection : nil
    }

    // MARK: Intents

    /// Sets the repository questions are about.
    ///
    /// Opening another one ends the threads about this one.
    public func setRepository(_ url: URL?) {
        guard url != repositoryURL else { return }
        repositoryURL = url
        for thread in threads { thread.stop() }
        threads = []
        clearSelection()
    }

    /// Records a selection the reviewer made in the diff.
    ///
    /// Picking lines in the gutter opens the ask box as soon as the drag ends; selected text shows the
    /// action bar first.
    public func select(_ selection: DiffSelection?, isSelecting: Bool) {
        if selection != self.selection { isComposing = false }
        self.selection = selection
        self.isSelecting = isSelecting
        if !isSelecting, selection?.granularity == .lines { isComposing = true }
    }

    /// Shows a thread's lines, without opening the ask box.
    public func show(_ selection: DiffSelection) {
        self.selection = selection
        isSelecting = false
        isComposing = false
    }

    public func clearSelection() {
        selection = nil
        isSelecting = false
        isComposing = false
    }

    /// Opens the ask box under the selected text.
    public func compose() {
        guard selection != nil else { return }
        isComposing = true
    }

    /// Starts a thread asking `question` about `anchor`, and clears the selection and draft.
    @discardableResult
    public func ask(_ question: String, about anchor: DiffAnchor) -> ReviewThread? {
        guard let repositoryURL, !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let thread = ReviewThread(anchor: anchor, agent: agent, workingDirectory: repositoryURL)
        threads.append(thread)
        thread.send(question)
        draft = ""
        clearSelection()
        return thread
    }

    /// Asks the agent to explain the selection.
    @discardableResult
    public func explain(_ anchor: DiffAnchor) -> ReviewThread? {
        ask(AskPrompt.explainQuestion, about: anchor)
    }

    /// Stops a thread and removes it.
    public func close(_ thread: ReviewThread) {
        thread.stop()
        threads.removeAll { $0.id == thread.id }
    }
}
