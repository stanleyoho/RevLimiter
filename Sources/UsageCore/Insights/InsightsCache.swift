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
                parse: () throws -> [InsightEvent], isCancelled: @Sendable () -> Bool) throws -> PackedEvents {
        let hit = records.withLock { storage -> PackedEvents? in
            if let stamp = file.stamp, let record = storage[source]?[file.url], record.stamp == stamp {
                return record.events
            }
            storage[source]?.removeValue(forKey: file.url)
            return nil
        }
        if let hit { return hit }
        guard !isCancelled() else { return PackedEvents([]) }
        let events = PackedEvents(try parse())
        if let stamp = file.stamp, !isCancelled() {
            let record = Record(stamp: stamp, events: events)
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

    var count: Int { rows.count }

    struct Fingerprint: Hashable {
        let first: Int
        let second: Int

        init(_ bytes: UnsafeRawBufferPointer) {
            func hash(_ seed: Int) -> Int {
                var hasher = Hasher()
                hasher.combine(seed)
                hasher.combine(bytes: bytes)
                return hasher.finalize()
            }
            first = hash(0)
            second = hash(1)
        }
    }

    func append(to events: inout [InsightEvent], accepting: ((Fingerprint) -> Bool)? = nil,
                isCancelled: () -> Bool = { false }) -> Bool {
        keys.withUnsafeBytes { bytes in
            var start = 0
            for (index, row) in rows.enumerated() {
                if index.isMultiple(of: 256), isCancelled() { return false }
                defer { start = row.keyEnd }
                var key: String?
                if row.hasKey {
                    let slice = UnsafeRawBufferPointer(rebasing: bytes[start..<row.keyEnd])
                    if let accepting {
                        guard accepting(Fingerprint(slice)) else { continue }
                    } else {
                        key = String(decoding: slice, as: UTF8.self)
                    }
                }
                events.append(InsightEvent(kind: row.kind, timestamp: row.timestamp, usage: row.usage,
                                           model: strings[row.model], project: strings[row.project],
                                           version: strings[row.version], dedupeKey: key,
                                           requestOutput: row.requestOutput, reasoningReported: row.reasoningReported))
            }
            return true
        }
    }
}
