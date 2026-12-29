import Foundation
import os
import Testing
@testable import UsageCore

struct InsightsParallelScanTests {
    private let root = "/Users/example/.claude/projects/a/"
    private let sessions = "/Users/example/.codex/sessions/rollout-"
    private let time = "2026-11-26T10:00:00Z"

    private func scanner(_ fs: FakeInsightsFileSystem) -> InsightsScanner {
        InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
    }

    @Test func orderedReports() throws {
        let tokens = Fixture.codexTokens(time: time, input: 10, cached: 0, output: 5, reasoning: 0)
        let fs = FakeInsightsFileSystem(files: [
            "/Users/example/.gemini/antigravity-cli/history.jsonl": ["{}"],
            root + "b.jsonl": [Fixture.claudeAssistant(id: "same", time: time, input: 90)],
            root + "a.jsonl": [Fixture.claudeAssistant(id: "same", time: time)],
            sessions + "a.jsonl": [tokens],
            sessions + "b.jsonl": [tokens]
        ], failing: [root + "bad.jsonl"])
        let scan = scanner(fs)
        let serial = try #require(scan.scan(enabled: true))
        var sources: [InsightsSource] = []
        let counts = OSAllocatedUnfairLock(initialState: [InsightsSource: [Int]]())
        let parallel = scan.scan(enabled: true, workers: 4, onProgress: { source, count, total in
            #expect(total > 0)
            counts.withLock { $0[source, default: []].append(count) }
        }, onReport: { source, report in
            sources.append(source)
            #expect(report == serial.reports[source])
            #expect(fs.readCalls == 6 + [1, 4, 6][sources.count - 1])
        })
        #expect(sources == [.gemini, .claude, .codex])
        #expect(serial.skippedFiles == 1)
        #expect(serial.reports[.claude]?.usage.last30Tokens == .value(30))
        #expect(serial.reports[.codex]?.usage.last30Tokens == .value(30))
        #expect(serial == parallel)
        for (source, total) in [(InsightsSource.gemini, 1), (.claude, 3), (.codex, 2)] {
            let values = counts.withLock { $0[source] ?? [] }
            #expect(values == values.sorted())
            #expect(values.first == 0)
            #expect(values.last == total)
        }
    }

    @Test func cancelDuringRead() {
        let files = Dictionary(uniqueKeysWithValues: (0..<100).map { (root + "\($0).jsonl", ["{}"]) })
        let fs = FakeInsightsFileSystem(files: files)
        let reports = OSAllocatedUnfairLock(initialState: [InsightsSource]())
        let progress = OSAllocatedUnfairLock(initialState: [Int]())
        let result = scanner(fs).scan(enabled: true, workers: 4, onProgress: { _, count, _ in
            progress.withLock { $0.append(count) }
        }, onReport: { source, _ in
            reports.withLock { $0.append(source) }
        }, isCancelled: { fs.readCalls > 0 })
        #expect(result == nil)
        #expect((1...4).contains(fs.readCalls))
        #expect(reports.withLock { $0 } == [.gemini])
        #expect(progress.withLock { $0 } == [0])
    }
}
