import DiffModel
import Foundation
import GitKit
import Highlighting
import os

extension ReviewModel {
    private static let logger = Logger(subsystem: "com.sohanprakash.Pilcrow", category: "Editor")

    /// Reads the names in the file being edited, and its language's keywords, to suggest while typing.
    ///
    /// Until they're ready, or if the file can't be read, the editor suggests names from its own text.
    func loadCompletions(for lines: EditableLines) {
        completionsTask?.cancel()
        editCompletions = nil
        guard let repository = editingRepository else { return }
        let reader = fileReader
        let highlighter = highlighter
        completionsTask = Task {
            var text = lines.text
            do {
                text = try await reader.contents(of: lines.path, in: repository)
            } catch {
                let reason = error.localizedDescription
                Self.logger.error(
                    "Couldn’t read \(lines.path, privacy: .public) for suggestions: \(reason, privacy: .public)")
            }
            var keywords: [String] = []
            if let language = SyntaxLanguage(path: lines.path) {
                do {
                    keywords = try await highlighter.keywords(of: language)
                } catch {
                    Self.logger.error("Couldn’t load keywords: \(error.localizedDescription, privacy: .public)")
                }
            }
            let index = await Self.index(text, keywords: keywords)
            guard !Task.isCancelled, editing == lines else { return }
            editCompletions = index
        }
    }

    @concurrent
    private nonisolated static func index(_ text: String, keywords: [String]) async -> CompletionIndex {
        CompletionIndex(text: text, keywords: keywords)
    }
}
