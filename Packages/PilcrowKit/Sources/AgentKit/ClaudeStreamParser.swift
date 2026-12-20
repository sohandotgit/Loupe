import Foundation

/// Turns Claude Code's `--output-format stream-json` lines into ``AgentEvent``s.
///
/// Each line is one JSON object. Only the parts Pilcrow shows are read; anything else, including
/// lines that aren't JSON, is skipped, so new fields in later versions don't break a run.
struct ClaudeStreamParser {
    private(set) var sessionID: String?
    private(set) var result: AgentResult?
    private(set) var errorMessage: String?
    /// Whether partial text arrived, in which case whole assistant messages repeat it and are skipped.
    private var hasStreamedText = false

    mutating func events(fromLine line: some StringProtocol) -> [AgentEvent] {
        guard let data = line.data(using: .utf8),
            let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let type = object["type"] as? String
        else { return [] }
        // Messages from subagents carry their parent's tool use; only the main conversation is shown.
        if let parent = object["parent_tool_use_id"] as? String, !parent.isEmpty { return [] }

        switch type {
        case "system":
            guard object["subtype"] as? String == "init", let id = object["session_id"] as? String else { return [] }
            sessionID = id
            return [.session(id: id)]
        case "stream_event":
            return streamEvent(object["event"] as? [String: Any])
        case "assistant":
            return assistantMessage(object["message"] as? [String: Any])
        case "result":
            return resultEvent(object)
        default:
            return []
        }
    }

    private mutating func streamEvent(_ event: [String: Any]?) -> [AgentEvent] {
        guard let event, event["type"] as? String == "content_block_delta",
            let delta = event["delta"] as? [String: Any], delta["type"] as? String == "text_delta",
            let text = delta["text"] as? String
        else { return [] }
        hasStreamedText = true
        return [.textDelta(text)]
    }

    private func assistantMessage(_ message: [String: Any]?) -> [AgentEvent] {
        guard let content = message?["content"] as? [[String: Any]] else { return [] }
        return content.compactMap { block in
            switch block["type"] as? String {
            case "text":
                guard !hasStreamedText, let text = block["text"] as? String, !text.isEmpty else { return nil }
                return .text(text)
            case "tool_use":
                guard let name = block["name"] as? String else { return nil }
                return .toolUse(AgentToolUse(name: name, detail: Self.detail(of: block["input"] as? [String: Any])))
            default:
                return nil
            }
        }
    }

    private mutating func resultEvent(_ object: [String: Any]) -> [AgentEvent] {
        let text = object["result"] as? String ?? ""
        let id = object["session_id"] as? String ?? sessionID
        if object["is_error"] as? Bool == true || object["subtype"] as? String != "success" {
            let message = text.isEmpty ? "The agent couldn’t finish its answer." : text
            errorMessage = message
            if Self.isSignInProblem(message) { return [.failed(.notSignedIn(.claudeCode))] }
            return [.failed(.agentFailed(message: message))]
        }
        let finished = AgentResult(text: text, sessionID: id, costInDollars: object["total_cost_usd"] as? Double)
        result = finished
        return [.finished(finished)]
    }

    /// The most telling input of a tool call: the file, pattern or command it was given.
    static func detail(of input: [String: Any]?) -> String? {
        guard let input else { return nil }
        for key in ["file_path", "path", "pattern", "query", "url", "command", "description"] {
            if let value = input[key] as? String, !value.isEmpty { return value }
        }
        return nil
    }

    static func isSignInProblem(_ message: String) -> Bool {
        let lowered = message.lowercased()
        return ["invalid api key", "please run /login", "not logged in", "oauth token has expired"].contains {
            lowered.contains($0)
        }
    }
}
