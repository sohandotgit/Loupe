import DiffModel
import Foundation

/// Writes the message an agent gets for a question about selected code, or a change to it.
enum AskPrompt {
    /// Longest excerpt sent as is; the agent can read the file for the rest.
    static let excerptLineLimit = 300

    /// What Explain asks.
    static let explainQuestion = "Explain what this code does, and what the change here does to it."

    /// The first message of a thread: how to answer, where the code is, the code and its diff, then the question.
    static func opening(question: String, anchor: DiffAnchor) -> String {
        """
        I’m reviewing a code change in this repository and have a question about some code in it. \
        Read files in the repository if you need more context, but don’t change anything. \
        Answer concisely in Markdown, and point to code by file and line.

        \(selectedCode(anchor))

        Question: \(question)
        """
    }

    /// The first message of a change: what may be edited, the code and its diff, then what to change.
    static func change(request: String, anchor: DiffAnchor) -> String {
        """
        I’m reviewing a code change in this repository and want you to change some code in it. \
        Make the change by editing files in the repository directly. Keep it to what I ask, and change \
        other code only where it has to change along with it. Don’t run commands and don’t commit; \
        I’ll review your edits as a diff. When you’re done, say in one or two sentences what you changed.

        \(selectedCode(anchor))

        Change: \(request)
        """
    }

    /// Where the selection is, its code, and the diff around it.
    private static func selectedCode(_ anchor: DiffAnchor) -> String {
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
            File: \(anchor.path)
            \(what) of \(version):

            ```\(language(of: anchor.path))
            \(lines.joined(separator: "\n"))
            ```\(truncation)

            The change around it:

            ```diff
            \(anchor.diffContext)
            ```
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
