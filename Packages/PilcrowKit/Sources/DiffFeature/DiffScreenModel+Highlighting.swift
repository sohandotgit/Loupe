import DiffModel
import Foundation
import Highlighting
import os

extension DiffScreenModel {
    private static let logger = Logger(subsystem: "com.sohanprakash.Pilcrow", category: "Highlighting")

    /// Colours a file's diff off the main actor; it shows in one colour until the colours are ready.
    func highlight(_ file: FileDiff) {
        highlightTask?.cancel()
        if let cached = highlightsByFile[file.id] {
            highlights = cached
            return
        }
        highlights = nil
        highlightTask = Task { [highlighter] in
            do {
                guard let coloured = try await highlighter.highlight(file), !Task.isCancelled else { return }
                highlightsByFile[file.id] = coloured
                if file.id == selectedFileID { highlights = coloured }
            } catch {
                // Colour is a nicety: the diff reads fine without it, so note why and carry on.
                Self.logger.error(
                    "Couldn’t colour \(file.path, privacy: .public): \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}
