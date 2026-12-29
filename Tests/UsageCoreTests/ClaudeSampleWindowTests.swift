import Foundation
import Testing
@testable import UsageCore

struct ClaudeSampleWindowTests {
    @Test(arguments: [60, 1800, 1801])
    func fiveHourFreshness(_ gap: Int) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let now = Date()
        let time = Int(now.timeIntervalSince1970)
        func write(_ name: String, age: Int, value: Int, keys: [String], reset: Int = 500) throws {
            let windows = keys.map { key in
                "\"\(key)\":{\"used_percentage\":\(value),\"resets_at\":\(time + reset)}"
            }
            let json = """
            {"v":1,"sampled_at":\(time - age),"rate_limits":{\(windows.joined(separator: ","))}}
            """
            try Data(json.utf8).write(to: folder.appendingPathComponent(name + ".json"))
        }
        let both = ["five_hour", "seven_day"]
        let provider = ClaudeProvider(directory: folder)
        try write("old", age: 4000, value: 30, keys: both)
        try write("recent", age: gap, value: 40, keys: both, reset: 400)
        let active = try await provider.fetch(now: now.addingTimeInterval(7200))
        #expect(active.limits.map(\.percentUsed) == [30, 30])
        try write("weekly", age: 0, value: 50, keys: ["seven_day"])
        try write("invalid", age: 0, value: 101, keys: ["five_hour"])
        let updated = try await provider.fetch(now: now)
        #expect(updated.limits.map(\.percentUsed) == (gap <= 1800 ? [30, 50] : [50]))
        #expect(updated.fetchedAt.timeIntervalSince1970 == Double(time))
        try write("restored", age: -1, value: 60, keys: ["five_hour"])
        let restored = try await provider.fetch(now: now.addingTimeInterval(1))
        #expect(restored.limits.map(\.percentUsed) == [60, 50])
    }

    @Test func fiveHourOnly() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let time = Int(Date().timeIntervalSince1970)
        let json = """
        {"v":1,"sampled_at":\(time),"rate_limits":{"five_hour":{"used_percentage":37,"resets_at":\(time+100)}}}
        """
        try Data(json.utf8).write(to: folder.appendingPathComponent("only.json"))
        let snapshot = try await ClaudeProvider(directory: folder).fetch(now: Date())
        #expect(snapshot.limits.map(\.percentUsed) == [37])
    }

    @Test(arguments: [1380, 1800, 1801, 12000])
    func sampleWindow(_ gap: Int) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let now = Date()
        let time = Int(now.timeIntervalSince1970)
        func write(_ name: String, age: Int, value: Int, keys: [String], reset: Int = 500) throws {
            let windows = keys.map { key in
                "\"\(key)\":{\"used_percentage\":\(value),\"resets_at\":\(time + reset)}"
            }
            let json = """
            {"v":1,"sampled_at":\(time - age),"rate_limits":{\(windows.joined(separator: ","))}}
            """
            try Data(json.utf8).write(to: folder.appendingPathComponent(name + ".json"))
        }
        let both = ["five_hour", "seven_day"]
        let high = gap == 1380 ? 9 : 99
        try write("low", age: 2000, value: 0, keys: both)
        try write("high", age: 2000 + gap, value: high, keys: both)
        try write("different", age: 0, value: 100, keys: ["five_hour"], reset: 439)
        let provider = ClaudeProvider(directory: folder)
        let snapshot = try await provider.fetch(now: now)
        let expected: Double = gap <= 1800 ? Double(high) : 0
        #expect(snapshot.limits.map(\.percentUsed) == [expected, expected])
        #expect(snapshot.fetchedAt.timeIntervalSince1970 == Double(time))
        try write("other", age: 0, value: 10, keys: ["seven_day"])
        let updated = try await provider.fetch(now: now)
        #expect(updated.limits.map(\.percentUsed) == [expected, 10])
    }
}
