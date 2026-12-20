import AgentKit
import DiffModel
import Foundation
import GitKit
import Testing

@testable import ReviewFeature

@MainActor
struct ChangeThreadTests {
    private let anchor = DiffAnchor(
        path: "Sources/Sync.swift", side: .new, lineNumbers: 46...48, excerpt: "attempt += 1", isPartial: false,
        diffContext: "@@ -40,3 +40,4 @@\n+attempt += 1")
    private let repository = URL(fileURLWithPath: "/tmp/orbit")

    private static let finished = AgentEvent.finished(
        AgentResult(text: "Added backoff.", sessionID: "s1", costInDollars: nil))

    /// A model whose agent edits `paths` on every run.
    private func model(editing paths: [String], changes: FakeChanges = FakeChanges()) -> (ReviewModel, FakeAgent) {
        let agent = FakeAgent(
            [
                .session(id: "s1"),
                .toolUse(AgentToolUse(name: "Read", detail: "/tmp/orbit/Sources/Sync.swift")),
                .toolUse(AgentToolUse(name: "Edit", detail: "/tmp/orbit/Sources/Sync.swift")),
                Self.finished,
            ],
            onRun: { _ in changes.edited = paths })
        let model = ReviewModel(agent: agent, changes: changes)
        model.setRepository(repository)
        return (model, agent)
    }

    @Test func aChangeEditsFilesThenWaitsForReview() async throws {
        let (model, agent) = model(editing: ["Sources/Sync.swift"])
        let versionBefore = model.workingTreeVersion

        let thread = try #require(model.change("Use exponential backoff", about: anchor))
        await thread.waitForAnswer()

        let change = try #require(thread.changeStage.pendingChange)
        #expect(change.files.map(\.path) == ["Sources/Sync.swift"])
        #expect(thread.commitMessage == "Use exponential backoff")
        #expect(
            thread.turns.first?.parts == [
                .tool("Read Sources/Sync.swift"), .edit("Edit Sources/Sync.swift"), .text("Added backoff."),
            ])
        let request = try #require(agent.received.first)
        #expect(request.access == .editFiles)
        #expect(request.prompt.contains("Change: Use exponential backoff"))
        #expect(request.prompt.contains("Don’t run commands and don’t commit"))
        #expect(model.workingTreeVersion > versionBefore)
        // One change at a time.
        #expect(!model.canChange)
        #expect(model.change("Another", about: anchor) == nil)
        #expect(model.ask("Questions still work", about: anchor) != nil)
    }

    @Test func committingTakesTheMessage() async throws {
        let changes = FakeChanges()
        let (model, _) = model(editing: ["Sources/Sync.swift"], changes: changes)
        let thread = try #require(model.change("Use backoff", about: anchor))
        await thread.waitForAnswer()

        thread.commitMessage = "Back off exponentially when syncing"
        thread.commitChange()
        await thread.waitForAnswer()

        #expect(thread.changeStage == .committed(hash: "abc1234"))
        #expect(thread.turns.last?.changeOutcome == .committed(hash: "abc1234"))
        #expect(changes.commitMessages == ["Back off exponentially when syncing"])
        #expect(changes.committedPaths == [["Sources/Sync.swift"]])
        #expect(model.canChange)
    }

    @Test func rejectingPutsTheFilesBack() async throws {
        let changes = FakeChanges()
        let (model, _) = model(editing: ["Sources/Sync.swift", "Sources/Retry.swift"], changes: changes)
        let thread = try #require(model.change("Use backoff", about: anchor))
        await thread.waitForAnswer()
        let version = model.workingTreeVersion

        thread.rejectChange()
        await thread.waitForAnswer()

        #expect(thread.changeStage == .reverted)
        #expect(changes.reverted == [["Sources/Sync.swift", "Sources/Retry.swift"]])
        #expect(model.workingTreeVersion > version)
        #expect(model.canChange)
    }

    @Test func aChangeOnUncommittedLinesIsKept() async throws {
        let changes = FakeChanges(canCommitAlone: false)
        let (model, _) = model(editing: ["Sources/Sync.swift"], changes: changes)
        let thread = try #require(model.change("Use backoff", about: anchor))
        await thread.waitForAnswer()
        #expect(thread.changeStage.pendingChange?.canCommitAlone == false)

        thread.keepChange()
        #expect(thread.changeStage == .kept)
        #expect(changes.commitMessages.isEmpty)
        #expect(model.canChange)
    }

    @Test func aFollowUpRefinesTheSameChange() async throws {
        let changes = FakeChanges()
        let (model, agent) = model(editing: ["Sources/Sync.swift"], changes: changes)
        let thread = try #require(model.change("Use backoff", about: anchor))
        await thread.waitForAnswer()

        model.send("Cap it at 30 seconds", in: thread)
        await thread.waitForAnswer()
        #expect(changes.checkpointCount == 1)
        #expect(agent.received.last?.prompt == "Cap it at 30 seconds")
        #expect(agent.received.last?.resumingSession == "s1")
        #expect(agent.received.last?.access == .editFiles)
        #expect(thread.commitMessage == "Use backoff")

        thread.commitChange()
        await thread.waitForAnswer()
        model.send("Now log each retry", in: thread)
        await thread.waitForAnswer()
        #expect(changes.checkpointCount == 2)
        #expect(thread.commitMessage == "Now log each retry")
    }

    @Test func aFollowUpWaitsWhileAnotherChangeIsOpen() async throws {
        let changes = FakeChanges()
        let (model, agent) = model(editing: ["Sources/Sync.swift"], changes: changes)
        let first = try #require(model.change("Use backoff", about: anchor))
        await first.waitForAnswer()
        first.keepChange()
        let second = try #require(model.change("Rename it", about: anchor))
        await second.waitForAnswer()

        #expect(!model.canSend(in: first))
        model.send("One more thing", in: first)
        #expect(agent.received.count == 2)
    }

    @Test func anAgentThatChangesNothingSaysSo() async throws {
        let (model, _) = model(editing: [])
        let thread = try #require(model.change("Make it faster", about: anchor))
        await thread.waitForAnswer()
        #expect(thread.changeStage == .unchanged)
        #expect(model.canChange)
    }
}
