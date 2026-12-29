import Foundation
import Testing
@testable import UsageCore

struct InsightsLineReducerTests {
    private let prefix = #"{"type":"user","uuid":"abc","timestamp":"2026-11-26T10:00:00Z","message":{"role":"user","content":"#
    private let long = String(repeating: "a", count: 1025)

    private func check(_ original: String, _ expected: String) {
        let reduced = InsightsLineReducer.reduce(Data(original.utf8))
        #expect(reduced == Data(expected.utf8))
        let events = ClaudeInsightsParser.parse(lines: [original])
        #expect(!events.isEmpty)
        #expect(ClaudeInsightsParser.parse(lines: [String(decoding: reduced, as: UTF8.self)]) == events)
    }

    @Test func contentLimits() {
        for length in [1024, 1025] {
            let value = String(repeating: "a", count: length)
            check(prefix + "\"\(value)\"}}", prefix + "\"\(length == 1024 ? value : "x")\"}}")
        }
        check(prefix + "\"" + long + #"\"type\":\"assistant\""}} "#, prefix + #""x"}} "#)
        check(prefix + "\"" + long + #"\\"}}"#, prefix + #""x"}}"#)
        check(prefix + "\"" + String(repeating: "字", count: 342) + "\"}}", prefix + #""x"}}"#)
    }

    @Test func toolResultEscapes() {
        let start = prefix + #"[{"type":"tool_result","tool_use_id":"t1","is_error":true,"content":""#
        let end = #""},{"type":"text","text":"hi"}]}}"#
        let text = String(repeating: #"字\"abc\\def\\\"測試"#, count: 120)
        check(start + text + end, start + "x" + end)
    }

    @Test func incomplete() {
        let line = prefix + "\"" + long + #"\",more"#
        let reduced = InsightsLineReducer.reduce(Data(line.utf8))
        #expect(reduced == Data(line.utf8))
        #expect(ClaudeInsightsParser.parse(lines: [line]).isEmpty)
        #expect(ClaudeInsightsParser.parse(lines: [String(decoding: reduced, as: UTF8.self)]).isEmpty)
    }
}
