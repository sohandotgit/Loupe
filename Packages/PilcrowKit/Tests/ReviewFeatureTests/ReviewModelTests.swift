import AgentKit
import DiffModel
import DiffTextView
import Foundation
import Testing

@testable import ReviewFeature

@MainActor
struct ReviewModelTests {
    private let anchor = DiffAnchor(
        path: "Sources/Sync.swift", side: .new, lineNumbers: 46...48, excerpt: "attempt += 1", isPartial: false,
        diffContext: "@@ -40,3 +40,4 @@\n+attempt += 1")
    private let repository = URL(fileURLWithPath: "/tmp/orbit")

    @Test func pickingLinesOpensTheAskBoxWhenTheDragEnds() {
        let model = ReviewModel(agent: FakeAgent([]), changes: FakeChanges())
        let lines = DiffSelection.lines(2, 4, side: .new)
        model.select(lines, isSelecting: true)
        #expect(model.accessoryPlacement == nil)
        model.select(lines, isSelecting: false)
        #expect(model.isComposing)
        #expect(model.accessoryPlacement == .belowSelection)
    }

    @Test func selectedTextShowsTheActionBarFirst() {
        let model = ReviewModel(agent: FakeAgent([]), changes: FakeChanges())
        let text = DiffSelection(
            side: .old, granularity: .text, anchor: DiffTextPosition(line: 1, offset: 0),
            head: DiffTextPosition(line: 1, offset: 4))
        model.select(text, isSelecting: false)
        #expect(model.accessoryPlacement == .aboveSelection)
        model.compose()
        #expect(model.accessoryPlacement == .belowSelection)
        model.select(nil, isSelecting: false)
        #expect(model.accessoryPlacement == nil)
        #expect(!model.isComposing)
    }

    @Test func showingAThreadsLinesDoesNotOpenTheAskBox() {
        let model = ReviewModel(agent: FakeAgent([]), changes: FakeChanges())
        model.show(.lines(1, 2, side: .new))
        #expect(model.selection != nil)
        #expect(model.accessoryPlacement == nil)
    }

    @Test func askingStartsAThreadAndStreamsTheAnswer() async throws {
        let agent = FakeAgent([
            .session(id: "s1"),
            .textDelta("It retries "),
            .toolUse(AgentToolUse(name: "Read", detail: "/tmp/orbit/Sources/Sync.swift")),
            .textDelta("with backoff."),
            .finished(AgentResult(text: "with backoff.", sessionID: "s1", costInDollars: nil)),
        ])
        let model = ReviewModel(agent: agent, changes: FakeChanges())
        model.setRepository(repository)
        model.select(.lines(0, 0, side: .new), isSelecting: false)
        model.draft = "Why retry?"

        let thread = try #require(model.ask(model.draft, about: anchor))
        await thread.waitForAnswer()

        #expect(model.selection == nil)
        #expect(model.draft.isEmpty)
        #expect(model.threads.count == 1)
        let turn = try #require(thread.turns.first)
        #expect(turn.question == "Why retry?")
        #expect(turn.parts == [.text("It retries "), .tool("Read Sources/Sync.swift"), .text("with backoff.")])
        #expect(turn.state == .finished)
        #expect(agent.received.first?.prompt.contains("Question: Why retry?") == true)
        #expect(agent.received.first?.prompt.contains("attempt += 1") == true)
        #expect(agent.received.first?.workingDirectory == repository)

        thread.send("And the cap?")
        await thread.waitForAnswer()
        #expect(agent.received.last?.prompt == "And the cap?")
        #expect(agent.received.last?.resumingSession == "s1")
        #expect(thread.turns.count == 2)
    }

    @Test func aFailureIsShownOnTheTurn() async throws {
        let model = ReviewModel(agent: FakeAgent([.failed(.notInstalled(.claudeCode))]), changes: FakeChanges())
        model.setRepository(repository)
        let thread = try #require(model.explain(anchor))
        await thread.waitForAnswer()
        #expect(thread.turns.first?.state == .failed(AgentError.notInstalled(.claudeCode).localizedDescription))
        #expect(!thread.isRunning)
    }

    @Test func anAgentThatEndsSilentlyStillEndsTheTurn() async throws {
        let model = ReviewModel(agent: FakeAgent([]), changes: FakeChanges())
        model.setRepository(repository)
        let thread = try #require(model.ask("Hm?", about: anchor))
        await thread.waitForAnswer()
        #expect(thread.turns.first?.state == .failed("The agent stopped without answering."))
    }

    @Test func openingAnotherRepositoryEndsTheThreads() throws {
        let model = ReviewModel(agent: FakeAgent([]), changes: FakeChanges())
        model.setRepository(repository)
        _ = try #require(model.ask("Why?", about: anchor))
        model.setRepository(URL(fileURLWithPath: "/tmp/other"))
        #expect(model.threads.isEmpty)
    }

    @Test func needsARepositoryAndAQuestion() {
        let model = ReviewModel(agent: FakeAgent([]), changes: FakeChanges())
        #expect(model.ask("Why?", about: anchor) == nil)
        model.setRepository(repository)
        #expect(model.ask("   ", about: anchor) == nil)
    }
}
