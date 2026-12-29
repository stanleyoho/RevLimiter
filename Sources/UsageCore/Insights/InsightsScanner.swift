import os
import Foundation

public struct InsightsScanResult: Equatable, Sendable {
    public var reports: [InsightsSource: InsightsReport]
    public var generatedAt: Date
    /// Files that could not be read; they never fail the scan.
    public var skippedFiles: Int
}

/// Finds the three agents' logs and builds one report per agent. Results stay in memory.
public struct InsightsScanner: Sendable {
    private let fileSystem: any InsightsFileSystem
    private let home: URL
    private let clock: @Sendable () -> Date
    private let timeZone: TimeZone

    public init(fileSystem: any InsightsFileSystem = LocalInsightsFileSystem(),
                home: URL = FileManager.default.homeDirectoryForCurrentUser,
                clock: @escaping @Sendable () -> Date = { Date() },
                timeZone: TimeZone = .current) {
        self.fileSystem = fileSystem
        self.home = home
        self.clock = clock
        self.timeZone = timeZone
    }

    var claudeRoot: URL { home.appendingPathComponent(".claude/projects") }
    var codexRoot: URL { home.appendingPathComponent(".codex/sessions") }
    var geminiHistory: URL { home.appendingPathComponent(".gemini/antigravity-cli/history.jsonl") }

    /// Returns nil, without calling the file system at all, while Insights is off.
    /// `isCancelled` is checked before every directory listing, every file and every 256 lines;
    /// once it is true the scan stops, touches no further file and returns nil.
    public func scan(enabled: Bool, workers: Int = 1, cache: InsightsCache? = nil,
                     onProgress: @Sendable (InsightsSource, Int, Int) -> Void = { _, _, _ in },
                     onReport: (InsightsSource, InsightsReport) -> Void = { _, _ in },
                     isCancelled: @Sendable () -> Bool = { false }) -> InsightsScanResult? {
        guard enabled, !isCancelled() else { return nil }
        let now = clock()
        var skipped = 0
        var seen = Set<PackedEvents.Fingerprint>()
        var reports: [InsightsSource: InsightsReport] = [:]
        var cancelled = false

        /// Lists a directory unless cancelled. nil = cancelled or unreadable (`failed` tells which).
        func list(_ url: URL, failed: inout Bool) -> [InsightsDirectoryEntry]? {
            if isCancelled() { cancelled = true; return nil }
            do { return try fileSystem.listDirectory(url) } catch { failed = true; return nil }
        }

        @Sendable func readLines(_ url: URL, _ handle: (Data) -> Void) throws {
            var count = 0
            try fileSystem.forEachLine(at: url) { line in
                count += 1
                if count % 256 == 0, isCancelled() { return false }
                handle(InsightsLineReducer.reduce(line))
                return true
            }
        }

        func collect(_ source: InsightsSource, files: [InsightsDirectoryEntry],
                     parse: @Sendable (URL) throws -> [InsightEvent]) {
            let state = OSAllocatedUnfairLock(initialState: Batch())
            if !files.isEmpty, !isCancelled() { onProgress(source, 0, files.count) }
            @Sendable func run() {
                while let index = state.withLock({ batch -> Int? in
                    guard batch.next < files.count, !isCancelled() else { return nil }
                    defer { batch.next += 1 }
                    return batch.next
                }) {
                    guard !isCancelled() else { return }
                    let file = files[index]
                    let parsed = try? autoreleasepool {
                        guard let cache else { return PackedEvents(try parse(file.url)) }
                        return try cache.events(for: file, source: source, parse: { try parse(file.url) },
                                                isCancelled: isCancelled)
                    }
                    state.withLock { batch in
                        guard !isCancelled() else { return }
                        if let parsed { batch.events[index] = parsed }
                        else { batch.failures += 1 }
                        let count = batch.events.count + batch.failures
                        let now = ContinuousClock.now
                        if count == files.count || now - batch.last >= .milliseconds(200) {
                            batch.last = now
                            onProgress(source, count, files.count)
                        }
                    }
                }
            }
            let width = min(workers, files.count)
            if width > 1 { DispatchQueue.concurrentPerform(iterations: width) { _ in run() } }
            else { run() }
            guard !isCancelled() else { cancelled = true; return }
            cache?.prune(source, keeping: files)
            let batch = state.withLock { $0 }
            skipped += batch.failures
            var events: [InsightEvent] = []
            events.reserveCapacity(batch.events.values.reduce(0) { $0 + $1.count })
            for index in files.indices {
                if isCancelled() { cancelled = true; return }
                guard let packed = batch.events[index] else { continue }
                guard packed.append(to: &events, accepting: { seen.insert($0).inserted }, isCancelled: isCancelled) else {
                    cancelled = true
                    return
                }
            }
            let report = InsightsAggregator(timeZone: timeZone).report(source: source, events: events, now: now)
            guard !isCancelled() else { cancelled = true; return }
            reports[source] = report
            onReport(source, report)
            cancelled = isCancelled()
        }

        // Only a regular `history.jsonl` is read (no link, no other file type). A missing one just means
        // Antigravity was never used.
        var geminiFiles: [InsightsDirectoryEntry] = []
        var geminiListFailed = false
        let geminiDir = geminiHistory.deletingLastPathComponent()
        if let entries = list(geminiDir, failed: &geminiListFailed) {
            geminiFiles = entries.filter { isReadableFile($0) && $0.url.lastPathComponent == geminiHistory.lastPathComponent }
        }
        if cancelled { return nil }
        collect(.gemini, files: geminiFiles) { url in
            // Held back until the whole file is read: a file that fails half-way contributes nothing.
            var pendingEvents: [InsightEvent] = []
            try readLines(url) { line in
                if let event = GeminiInsightsParser.parse(line: line) { pendingEvents.append(event) }
            }
            return pendingEvents
        }
        if cancelled { return nil }

        // `~/.claude/projects/*/*.jsonl`
        var claudeFiles: [InsightsDirectoryEntry] = []
        var rootFailed = false
        if let projects = list(claudeRoot, failed: &rootFailed) {
            for project in projects where project.isDirectory && !project.isSymbolicLink {
                var failed = false
                if let entries = list(project.url, failed: &failed) {
                    claudeFiles += entries.filter { isReadableFile($0) && $0.url.pathExtension == "jsonl" }
                } else if cancelled { return nil } else if failed { skipped += 1 }
            }
        }
        if cancelled { return nil }
        collect(.claude, files: claudeFiles.sorted { $0.url.path < $1.url.path }) { url in
            var parser = ClaudeInsightsParser()
            try readLines(url) { parser.consume($0) }
            return parser.finish()
        }
        if cancelled { return nil }

        // `~/.codex/sessions/**/rollout-*.jsonl`
        var codexFiles: [InsightsDirectoryEntry] = []
        var pending = [codexRoot]
        while let dir = pending.popLast() {
            var failed = false
            guard let entries = list(dir, failed: &failed) else {
                if cancelled { return nil }
                if failed, dir != codexRoot { skipped += 1 }
                continue
            }
            for entry in entries {
                if entry.isDirectory {
                    if !entry.isSymbolicLink { pending.append(entry.url) }
                } else if isReadableFile(entry), entry.url.pathExtension == "jsonl", entry.url.lastPathComponent.hasPrefix("rollout-") {
                    codexFiles.append(entry)
                }
            }
        }
        collect(.codex, files: codexFiles.sorted { $0.url.path < $1.url.path }) { url in
            var parser = CodexInsightsParser()
            try readLines(url) { parser.consume($0) }
            return parser.finish()
        }
        if cancelled { return nil }

        return InsightsScanResult(reports: reports, generatedAt: now, skippedFiles: skipped)
    }

    private func isReadableFile(_ entry: InsightsDirectoryEntry) -> Bool {
        !entry.isDirectory && !entry.isSymbolicLink && entry.isRegularFile
    }
}

private struct Batch: Sendable {
    var next = 0
    var failures = 0
    var events: [Int: PackedEvents] = [:]
    var last = ContinuousClock.now
}
