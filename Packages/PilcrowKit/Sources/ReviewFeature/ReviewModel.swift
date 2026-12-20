import AgentKit
import DiffModel
import DiffTextView
import Foundation
import GitKit
import Highlighting
import Observation

/// Review state for one window: what's selected in the diff, the question or change being written, and the threads.
@Observable
public final class ReviewModel {
    /// What the ask box sends.
    public enum Intent: Hashable, Sendable {
        case ask
        case change
    }

    /// What the reviewer selected in the diff on screen.
    public private(set) var selection: DiffSelection?
    /// Whether the reviewer is still dragging out ``selection``.
    public private(set) var isSelecting = false
    /// Whether the ask box is open under the selection.
    public private(set) var isComposing = false
    /// What the ask box was opened for, which decides its main button.
    public private(set) var intent = Intent.ask
    /// The question or change being written in the ask box.
    public var draft = ""
    /// Conversations, oldest first.
    public private(set) var threads: [ReviewThread] = []
    /// The lines being rewritten by hand in the editor over the window.
    public private(set) var editing: EditableLines?
    /// The editor's text.
    public var editText = ""
    public private(set) var isSavingEdit = false
    /// Why the last save didn't work.
    public private(set) var editError: String?
    /// Words to suggest in the editor, once they're read from the file being edited.
    public internal(set) var editCompletions: CompletionIndex?
    /// Goes up each time an agent's change, or committing or rejecting one, alters the working tree,
    /// so the window reads the diff again.
    public private(set) var workingTreeVersion = 0

    private let agent: any AgentProviding
    private let changes: any ChangeTracking & LineEditing
    /// Colours the code in the editor.
    let highlighter: any SyntaxHighlighting
    @ObservationIgnored private var repository: Repository?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored var completionsTask: Task<Void, Never>?
    /// The repository edits are written to.
    var editingRepository: Repository? { repository }
    /// Reads the file being edited, for its names.
    var fileReader: any LineEditing { changes }

    public init(
        agent: any AgentProviding, changes: any ChangeTracking & LineEditing,
        highlighter: any SyntaxHighlighting = SyntaxHighlighter()
    ) {
        self.agent = agent
        self.changes = changes
        self.highlighter = highlighter
    }

    public var agentName: String { agent.kind.displayName }

    /// Whether a change can start now: one change is open at a time, so each diff holds only its own edits.
    public var canChange: Bool {
        repository != nil && !threads.contains { $0.changeStage.isOpen }
    }

    /// What floats next to the selection: the ask box under it, the action bar over selected text, or nothing.
    ///
    /// Nothing floats while editing: the editor opens over the whole window instead.
    public var accessoryPlacement: DiffAccessoryPlacement? {
        guard let selection, !isSelecting, !selection.isEmpty, editing == nil else { return nil }
        if isComposing { return .belowSelection }
        return selection.granularity == .text ? .aboveSelection : nil
    }

    // MARK: Intents

    /// Sets the repository questions are about.
    ///
    /// Opening another one ends the threads about this one.
    public func setRepository(_ url: URL?) {
        guard url != repository?.rootURL else { return }
        repository = url.map(Repository.init(rootURL:))
        for thread in threads { thread.stop() }
        threads = []
        clearSelection()
    }

    /// Records a selection the reviewer made in the diff.
    ///
    /// Picking lines in the gutter opens the ask box as soon as the drag ends; selected text shows the
    /// action bar first.
    public func select(_ selection: DiffSelection?, isSelecting: Bool) {
        if selection != self.selection {
            isComposing = false
            stopEditing()
        }
        self.selection = selection
        self.isSelecting = isSelecting
        if !isSelecting, selection?.granularity == .lines, !isComposing {
            intent = .ask
            isComposing = true
        }
    }

    /// Shows a thread's lines, without opening the ask box.
    public func show(_ selection: DiffSelection) {
        self.selection = selection
        isSelecting = false
        isComposing = false
        stopEditing()
    }

    public func clearSelection() {
        selection = nil
        isSelecting = false
        isComposing = false
        stopEditing()
    }

    // MARK: Editing by hand

    /// Opens the editor over the window, holding the text of the lines to edit.
    public func edit(_ lines: EditableLines) {
        guard selection != nil else { return }
        isComposing = false
        editing = lines
        editText = lines.text
        editError = nil
        loadCompletions(for: lines)
    }

    /// Closes the editor without saving.
    public func stopEditing() {
        saveTask?.cancel()
        saveTask = nil
        completionsTask?.cancel()
        completionsTask = nil
        editCompletions = nil
        editing = nil
        editText = ""
        editError = nil
        isSavingEdit = false
    }

    /// Writes the editor's text over the lines in the working tree, then reads the diff again.
    public func saveEdit() {
        guard let editing, let repository, !isSavingEdit else { return }
        let text = editText
        isSavingEdit = true
        editError = nil
        saveTask = Task { [weak self, changes] in
            do {
                try await changes.replace(editing, with: text, in: repository)
                guard let self, !Task.isCancelled else { return }
                self.clearSelection()
                self.workingTreeVersion += 1
            } catch {
                guard let self, !Task.isCancelled else { return }
                self.isSavingEdit = false
                self.editError = error.localizedDescription
            }
        }
    }

    /// Waits for a save in flight, for tests.
    func waitForSave() async {
        await saveTask?.value
    }

    /// Opens the ask box under the selection, to ask about it or to describe a change.
    public func compose(_ intent: Intent = .ask) {
        guard selection != nil else { return }
        self.intent = intent
        isComposing = true
    }

    /// Starts a thread asking `question` about `anchor`, and clears the selection and draft.
    @discardableResult
    public func ask(_ question: String, about anchor: DiffAnchor) -> ReviewThread? {
        start(.question, with: question, about: anchor)
    }

    /// Starts a thread in which the agent edits the working tree as `request` says, and clears the
    /// selection and draft.
    ///
    /// Nothing starts while another change is open; see ``canChange``.
    @discardableResult
    public func change(_ request: String, about anchor: DiffAnchor) -> ReviewThread? {
        guard canChange else { return nil }
        return start(.change, with: request, about: anchor)
    }

    /// Sends a follow-up in `thread`.
    ///
    /// In a change thread it refines the change under review, or starts a new change if none is open
    /// anywhere else.
    public func send(_ text: String, in thread: ReviewThread) {
        if thread.kind == .change, thread.changeStage.isSettled, !canChange { return }
        thread.send(text)
    }

    /// Whether a follow-up can be sent in `thread` now.
    public func canSend(in thread: ReviewThread) -> Bool {
        guard !thread.isBusy else { return false }
        return thread.kind == .question || thread.changeStage.isOpen || canChange
    }

    /// Reads each change under review again, after the reviewer may have edited its files elsewhere.
    public func refreshChanges() {
        for thread in threads { thread.refreshChange() }
    }

    private func start(_ kind: ReviewThread.Kind, with text: String, about anchor: DiffAnchor) -> ReviewThread? {
        guard let repository, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        let thread = ReviewThread(
            kind: kind, anchor: anchor, agent: agent, repository: repository, changes: changes,
            didChangeWorkingTree: { [weak self] in self?.workingTreeVersion += 1 })
        threads.append(thread)
        thread.send(text)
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
    ///
    /// A change it made stays in the working tree, uncommitted, like one the reviewer kept.
    public func close(_ thread: ReviewThread) {
        let hadChange = thread.changeStage.isOpen
        thread.stop()
        threads.removeAll { $0.id == thread.id }
        if hadChange { workingTreeVersion += 1 }
    }
}
