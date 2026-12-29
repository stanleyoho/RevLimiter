import Foundation
import os
import Testing
@testable import UsageCore

private struct StampedFiles: InsightsFileSystem {
    let base: FakeInsightsFileSystem
    let changed: String?
    let cancelled = OSAllocatedUnfairLock(initialState: false)

    func listDirectory(_ url: URL) throws -> [InsightsDirectoryEntry] {
        try base.listDirectory(url).map { entry in
            var file = entry
            file.stamp = InsightsFileStamp(inode: 1, size: 100, modifiedSeconds: 1,
                                           modifiedNanoseconds: entry.url.path == changed ? 2 : 1,
                                           changedSeconds: 1, changedNanoseconds: 0)
            return file
        }
    }

    func forEachLine(at url: URL, _ body: (Data) -> Bool) throws {
        var count = 0
        try base.forEachLine(at: url) { line in
            count += 1
            if count == 256 { cancelled.withLock { $0 = true } }
            return body(line)
        }
    }
}

struct InsightsCacheTests {
    private let a = "/Users/example/.claude/projects/a/a.jsonl"
    private let b = "/Users/example/.claude/projects/a/b.jsonl"
    private let c = "/Users/example/.codex/sessions/rollout-c.jsonl"
    private let d = "/Users/example/.codex/sessions/rollout-d.jsonl"
    private let time = "2026-11-26T10:00:00Z"
    private let cache = InsightsCache()

    private func scanner(_ fs: any InsightsFileSystem) -> InsightsScanner {
        InsightsScanner(fileSystem: fs, home: Fixture.home, clock: { Fixture.now }, timeZone: Fixture.taipei)
    }

    @Test func reuseAndChanges() throws {
        let tokens = Fixture.codexTokens(time: time, input: 10, cached: 0, output: 5, reasoning: 0)
        var files = [a: [Fixture.claudeAssistant(id: "same", time: time, input: 90)],
                     b: [Fixture.claudeAssistant(id: "same", time: time)], c: [tokens], d: [tokens]]
        let fs = StampedFiles(base: FakeInsightsFileSystem(files: files), changed: nil)
        let scan = scanner(fs)
        let expected = try #require(scan.scan(enabled: true))
        #expect(scan.scan(enabled: true, workers: 4, cache: cache) == expected)
        let reads = fs.base.readCalls
        #expect(scan.scan(enabled: true, workers: 4, cache: cache) == expected)
        #expect(fs.base.readCalls == reads)

        files[a] = nil
        files[c] = [Fixture.codexTokens(time: time, input: 20, cached: 0, output: 5, reasoning: 0)]
        let added = d + ".jsonl"
        files[added] = [tokens]
        let next = StampedFiles(base: FakeInsightsFileSystem(files: files), changed: c)
        let refreshed = scanner(next).scan(enabled: true, workers: 4, cache: cache)
        #expect(next.base.readPaths.sorted() == [c, added].sorted())
        #expect(refreshed == scanner(next).scan(enabled: true))
        _ = scan.scan(enabled: true, cache: cache)
        #expect(fs.base.readPaths.suffix(2).sorted() == [a, c].sorted())
    }

    @Test func missingStampAndRecovery() {
        let files = [a: [Fixture.claudeAssistant(id: "one", time: time)]]
        let base = FakeInsightsFileSystem(files: files)
        let scan = scanner(base)
        _ = scan.scan(enabled: true, cache: cache)
        _ = scan.scan(enabled: true, cache: cache)
        #expect(base.readCalls == 2)
        let good = scanner(StampedFiles(base: base, changed: nil))
        let result = good.scan(enabled: true, cache: cache)
        let broken = FakeInsightsFileSystem(files: files, failAfterFirstLine: [a])
        let bad = scanner(StampedFiles(base: broken, changed: a))
        for _ in 0..<2 {
            let failed = bad.scan(enabled: true, cache: cache)
            #expect(failed?.skippedFiles == 1)
            #expect(failed == bad.scan(enabled: true))
        }
        #expect(broken.readCalls == 4)
        #expect(good.scan(enabled: true, cache: cache) == result)
        #expect(base.readCalls == 4)
    }

    @Test func cancelledFile() throws {
        let lines = (0..<300).map { Fixture.claudeAssistant(id: String($0), time: time) }
        let fs = StampedFiles(base: FakeInsightsFileSystem(files: [a: lines]), changed: nil)
        let scan = scanner(fs)
        #expect(scan.scan(enabled: true, cache: cache, isCancelled: { fs.cancelled.withLock { $0 } }) == nil)
        let recovered = try #require(scan.scan(enabled: true, cache: cache))
        #expect(fs.base.readCalls == 2)
        #expect(recovered == scan.scan(enabled: true))
    }

    @Test func roundTrip() {
        let kinds: [InsightEvent.Kind] = [.reply(isSidechain: true), .reply(isSidechain: false), .tokens,
            .userMessage, .toolCall, .toolResult(success: true), .toolResult(success: false),
            .approval(auto: true), .approval(auto: false), .compaction, .activity]
        let events = kinds.flatMap { kind in
            [InsightEvent(kind: kind, timestamp: Fixture.now),
             InsightEvent(kind: kind, timestamp: Fixture.now, model: "", project: "", version: "",
                          dedupeKey: "", requestOutput: 0),
             InsightEvent(kind: kind, timestamp: Fixture.now,
                          usage: TokenUsage(input: 1, cacheRead: 2, cacheWrite: 3, output: 4, reasoning: 5),
                          model: "model", project: "專案", version: "v1", dedupeKey: "鍵🔑", requestOutput: 7,
                          reasoningReported: true)]
        }
        var restored: [InsightEvent] = []
        #expect(PackedEvents(events).append(to: &restored))
        #expect(restored == events)
    }

    @Test func appendChangesStamp() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("test.jsonl")
        try Data().write(to: file)
        let fs = LocalInsightsFileSystem()
        let before = try #require(fs.listDirectory(dir).first?.stamp)
        let handle = try FileHandle(forWritingTo: file)
        try handle.write(contentsOf: Data("abc".utf8))
        try handle.close()
        let after = try #require(fs.listDirectory(dir).first?.stamp)
        #expect(before != after)
    }
}
