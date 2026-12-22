import AgentKit
import DiffModel
import DiffTextView
import Foundation
import GitKit
import Highlighting
import Testing

@testable import ReviewFeature

@MainActor
struct HandEditingTests {
    private let lines = EditableLines(
        path: "Sources/Sync.swift", lineNumbers: 4...5, lines: ["let a = 1", "let b = 2"])

    private func model(_ changes: FakeChanges) -> ReviewModel {
        let model = ReviewModel(agent: FakeAgent([]), changes: changes)
        model.setRepository(URL(fileURLWithPath: "/tmp/orbit"))
        model.select(.lines(3, 4, side: .new), isSelecting: false)
        return model
    }

    @Test func editingStartsWithTheLinesAndSavesTheText() async {
        let changes = FakeChanges()
        let model = model(changes)
        model.edit(lines)
        #expect(!model.isComposing)
        #expect(model.editText == "let a = 1\nlet b = 2")
        #expect(model.accessoryPlacement == nil)

        model.editText = "let a = 10"
        let version = model.workingTreeVersion
        model.saveEdit()
        await model.waitForSave()

        #expect(changes.replacements.map(\.text) == ["let a = 10"])
        #expect(changes.replacements.first?.lines == lines)
        #expect(model.editing == nil)
        #expect(model.selection == nil)
        #expect(model.workingTreeVersion == version + 1)
    }

    @Test func aFailedSaveKeepsTheEditorOpen() async {
        let changes = FakeChanges()
        changes.failEdits(with: .fileChangedOnDisk(path: "Sources/Sync.swift"))
        let model = model(changes)
        model.edit(lines)
        model.editText = "let a = 10"
        model.saveEdit()
        await model.waitForSave()

        #expect(model.editing == lines)
        #expect(model.editText == "let a = 10")
        #expect(model.editError == GitError.fileChangedOnDisk(path: "Sources/Sync.swift").localizedDescription)
        #expect(!model.isSavingEdit)
    }

    @Test func anotherSelectionClosesTheEditor() {
        let model = model(FakeChanges())
        model.edit(lines)
        model.select(.lines(7, 8, side: .new), isSelecting: true)
        #expect(model.editing == nil)
    }

    @Test func editingSuggestsNamesFromTheFileAndKeywords() async throws {
        let model = model(FakeChanges())
        model.edit(lines)
        await model.completionsTask?.value
        let completions = try #require(model.editCompletions)
        #expect(completions.completions(for: "tot") == ["totalCount", "totalSum"])
        #expect(completions.completions(for: "gua").contains("guard"))
        model.stopEditing()
        #expect(model.editCompletions == nil)
    }
}
