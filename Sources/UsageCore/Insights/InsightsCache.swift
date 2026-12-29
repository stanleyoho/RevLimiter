import Foundation
import os

public final class InsightsCache: Sendable {
    private struct Record: Sendable {
        let stamp: InsightsFileStamp
        let events: PackedEvents
    }

    private let records = OSAllocatedUnfairLock(initialState: [InsightsSource: [URL: Record]]())

    public init() {}

    func events(for file: InsightsDirectoryEntry, source: InsightsSource,
                parse: () throws -> [InsightEvent], isCancelled: @Sendable () -> Bool) throws -> [InsightEvent] {
        let hit = records.withLock { storage -> PackedEvents? in
            if let stamp = file.stamp, let record = storage[source]?[file.url], record.stamp == stamp {
                return record.events
            }
            storage[source]?.removeValue(forKey: file.url)
            return nil
        }
        if let hit { return hit.unpack() }
        guard !isCancelled() else { return [] }
        let events = try parse()
        if let stamp = file.stamp, !isCancelled() {
            let record = Record(stamp: stamp, events: PackedEvents(events))
            records.withLock {
                if !isCancelled() { $0[source, default: [:]][file.url] = record }
            }
        }
        return events
    }

    func prune(_ source: InsightsSource, keeping files: [InsightsDirectoryEntry]) {
        let urls = Set(files.map(\.url))
        records.withLock { storage in
            storage[source] = storage[source]?.filter { urls.contains($0.key) }
        }
    }
}

struct PackedEvents: Sendable {
    private struct Row: Sendable {
        let timestamp: Date
        let usage: TokenUsage
        let requestOutput: Int?
        let keyEnd: Int
        let model: Int
        let project: Int
        let version: Int
        let kind: InsightEvent.Kind
        let reasoningReported: Bool
        let hasKey: Bool
    }

    private let rows: [Row]
    private let keys: [UInt8]
    private let strings: [String?]

    init(_ events: [InsightEvent]) {
        var table: [String?] = [nil]
        var indices: [String: Int] = [:]
        func index(_ value: String?) -> Int {
            guard let value else { return 0 }
            if let existing = indices[value] { return existing }
            indices[value] = table.count
            table.append(value)
            return table.count - 1
        }
        var bytes: [UInt8] = []
        rows = events.map { event in
            if let key = event.dedupeKey { bytes.append(contentsOf: key.utf8) }
            return Row(timestamp: event.timestamp, usage: event.usage, requestOutput: event.requestOutput,
                       keyEnd: bytes.count, model: index(event.model), project: index(event.project),
                       version: index(event.version), kind: event.kind, reasoningReported: event.reasoningReported,
                       hasKey: event.dedupeKey != nil)
        }
        keys = bytes
        strings = table
    }

    func unpack() -> [InsightEvent] {
        var start = 0
        return rows.map { row in
            defer { start = row.keyEnd }
            let key = row.hasKey ? String(decoding: keys[start..<row.keyEnd], as: UTF8.self) : nil
            return InsightEvent(kind: row.kind, timestamp: row.timestamp, usage: row.usage,
                                model: strings[row.model], project: strings[row.project], version: strings[row.version],
                                dedupeKey: key, requestOutput: row.requestOutput, reasoningReported: row.reasoningReported)
        }
    }
}
