import Testing

@testable import AgentKit

struct ClaudeStreamParserTests {
    private func events(_ lines: [String]) -> [AgentEvent] {
        var parser = ClaudeStreamParser()
        return lines.flatMap { parser.events(fromLine: $0) }
    }

    @Test func streamsTextToolsAndTheResult() {
        let events = events([
            #"{"type":"system","subtype":"init","session_id":"s1","tools":["Read"]}"#,
            #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"#
                + #""delta":{"type":"text_delta","text":"Let me "}},"parent_tool_use_id":null}"#,
            #"{"type":"stream_event","event":{"type":"content_block_delta","index":0,"#
                + #""delta":{"type":"text_delta","text":"look."}}}"#,
            #"{"type":"assistant","message":{"content":[{"type":"text","text":"Let me look."},"#
                + #"{"type":"tool_use","id":"t1","name":"Read","input":{"file_path":"/repo/a.swift"}}]}}"#,
            #"{"type":"user","message":{"content":[{"type":"tool_result","tool_use_id":"t1"}]}}"#,
            #"{"type":"result","subtype":"success","is_error":false,"result":"Done.","session_id":"s1","#
                + #""total_cost_usd":0.01}"#,
        ])
        #expect(
            events == [
                .session(id: "s1"),
                .textDelta("Let me "),
                .textDelta("look."),
                .toolUse(AgentToolUse(name: "Read", detail: "/repo/a.swift")),
                .finished(AgentResult(text: "Done.", sessionID: "s1", costInDollars: 0.01)),
            ])
    }

    @Test func usesWholeMessagesWithoutPartialText() {
        let events = events([
            #"{"type":"assistant","message":{"content":[{"type":"text","text":"Hello"}]}}"#
        ])
        #expect(events == [.text("Hello")])
    }

    @Test func skipsSubagentsAndNoise() {
        let events = events([
            "Warning: something unrelated",
            "",
            #"{"type":"assistant","parent_tool_use_id":"t9","message":{"content":[{"type":"text","text":"x"}]}}"#,
            #"{"type":"rate_limit_event"}"#,
        ])
        #expect(events.isEmpty)
    }

    @Test func reportsErrors() {
        #expect(
            events([#"{"type":"result","subtype":"error_during_execution","is_error":true,"result":"Boom"}"#])
                == [.failed(.agentFailed(message: "Boom"))])
        #expect(
            events([
                #"{"type":"result","subtype":"success","is_error":true,"result":"Invalid API key · Please run /login"}"#
            ])
                == [.failed(.notSignedIn(.claudeCode))])
    }

    @Test func describesToolInputs() {
        #expect(ClaudeStreamParser.detail(of: ["pattern": "TODO", "path": ""]) == "TODO")
        #expect(ClaudeStreamParser.detail(of: ["other": 1]) == nil)
        #expect(AgentToolUse(name: "Grep", detail: "TODO").summary == "Grep TODO")
    }
}
