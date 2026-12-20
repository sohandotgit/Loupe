import DiffModel
import Foundation

/// Writes the message an agent gets for a question about selected code.
enum AskPrompt {
    /// Longest excerpt sent as is; the agent can read the file for the rest.
    static let excerptLineLimit = 300

    /// What Explain asks.
    static let explainQuestion = "Explain what this code does, and what the change here does to it."

    /// The first message of a thread: how to answer, where the code is, the code and its diff, then the question.
    static func opening(question: String, anchor: DiffAnchor) -> String {
        let version = anchor.side == .new ? "the new version (after the change)" : "the old version (before the change)"
        let what =
            anchor.isPartial ? "Selected text from \(anchor.lineDescription.lowercased())" : anchor.lineDescription
        var lines = anchor.excerpt.split(separator: "\n", omittingEmptySubsequences: false)
        var truncation = ""
        if lines.count > excerptLineLimit {
            truncation =
                "\n(Only the first \(excerptLineLimit) of \(lines.count) lines are shown; read the file for the rest.)"
            lines = Array(lines.prefix(excerptLineLimit))
        }
        return """
            I’m reviewing a code change in this repository and have a question about some code in it. \
            Read files in the repository if you need more context, but don’t change anything. \
            Answer concisely in Markdown, and point to code by file and line.

            File: \(anchor.path)
            \(what) of \(version):

            ```\(language(of: anchor.path))
            \(lines.joined(separator: "\n"))
            ```\(truncation)

            The change around it:

            ```diff
            \(anchor.diffContext)
            ```

            Question: \(question)
            """
    }

    /// A Markdown code fence language for a path, or none when it isn't a common one.
    static func language(of path: String) -> String {
        let fileExtension = URL(fileURLWithPath: path).pathExtension.lowercased()
        let known = [
            "swift": "swift", "m": "objectivec", "h": "c", "c": "c", "cpp": "cpp", "rs": "rust", "go": "go",
            "py": "python", "rb": "ruby", "js": "javascript", "jsx": "jsx", "ts": "typescript", "tsx": "tsx",
            "java": "java", "kt": "kotlin", "json": "json", "yml": "yaml", "yaml": "yaml", "md": "markdown",
            "sh": "bash", "html": "html", "css": "css", "sql": "sql",
        ]
        return known[fileExtension] ?? ""
    }
}
