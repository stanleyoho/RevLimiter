import Foundation
import Testing
@testable import UsageCore

struct ReportTests {
    let secret = "/Users/someone/x a@b.co sk-secret Asia/Taipei Mac14,9 97%"
    let now = Date(timeIntervalSince1970: 1798000000)

    func folder() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    func fixture(_ symbol: String = "parseLimits(_:)") -> String {
        """
        {"bug_type":"309","bundleID":"test.rlcrash","app_version":"1.2.0","name":"\(secret)"}
        {"captureTime":"2026-12-29 14:08:38.6167 +0800","exception":{"type":"EXC_BREAKPOINT"},
        "faultingThread":0,"threads":[{"frames":[{"imageIndex":0,"symbol":"system"},{"imageIndex":1,"inline":true,"symbol":"skip"},{"imageIndex":1,"symbol":"\(symbol)"}]}],
        "usedImages":[{},{"CFBundleIdentifier":"test.rlcrash"}],"path":"\(secret)"}
        """
    }

    func read(_ directory: URL) async -> String {
        await CrashReport.read(directory: directory, bundle: "test.rlcrash", version: "1.2.0")
    }

    @Test func crash() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("Revlimiter-a.ips")
        let valid = "Last crash 2026-12-29 14:08, version 1.2.0\nEXC_BREAKPOINT parseLimits(_:)"
        try Data(fixture().utf8).write(to: file)
        #expect(await read(dir) == valid)
        for symbol in ["/Users/someone/x", "a\\tb", "a@b.co", ""] {
            try Data(fixture(symbol).utf8).write(to: file)
            #expect(await read(dir).hasSuffix("EXC_BREAKPOINT unknown"))
        }
        try Data(fixture(String(repeating: "x", count: 121)).utf8).write(to: file)
        #expect(await read(dir).hasSuffix("EXC_BREAKPOINT " + String(repeating: "x", count: 120)))
        for (key, replacement) in [("test.rlcrash","other"),("1.2.0","2.0"),("309","300")] {
            try Data(fixture().replacingOccurrences(of: key, with: replacement).utf8).write(to: file)
            #expect(await read(dir) == "Last crash: none")
        }
        for header in [#"{"bug_type":"309","bundleID":"test.rlcrash","app_version":"2.0"}"#, #"{"bug_type":"298"}"#] {
            try Data((header + "\n{}").utf8).write(to: file)
            #expect(await read(dir) == "Last crash: none")
        }
        for (key, replacement) in [("Thread\":0","Thread\":1"),("Thread\":0","Thread\":-1"),("Index\":1","Index\":2"),("Index\":1","Index\":-1")] {
            try Data(fixture().replacingOccurrences(of: key, with: replacement).utf8).write(to: file)
            #expect(await read(dir).hasSuffix("unknown"))
        }
        try Data(fixture().replacingOccurrences(of: "EXC_BREAKPOINT", with: "bad").utf8).write(to: file)
        #expect(await read(dir).hasSuffix("unknown parseLimits(_:)"))
        for value in ["", String(fixture().dropLast()), fixture().replacingOccurrences(of: "Thread\":0", with: "Thread\":true")] {
            try Data(value.utf8).write(to: file)
            #expect(await read(dir) == "Last crash: unreadable")
        }
        let older = dir.appendingPathComponent("Revlimiter-b.ips")
        try Data(fixture().utf8).write(to: older)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: older.path)
        #expect(await read(dir) == valid)
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: older)
        try Data(count: 2_097_153).write(to: older)
        let other = dir.appendingPathComponent("Other.ips")
        try Data(fixture().utf8).write(to: other)
        try FileManager.default.removeItem(at: file)
        try FileManager.default.createSymbolicLink(at: file, withDestinationURL: other)
        #expect(await read(dir) == "Last crash: none")
        try Data(fixture().utf8).write(to: older)
        try FileManager.default.setAttributes([.modificationDate: now], ofItemAtPath: older.path)
        for i in 0..<20 {
            let newer = dir.appendingPathComponent("Revlimiter-\(i).ips")
            try Data(fixture().replacingOccurrences(of: "309", with: "300").utf8).write(to: newer)
            try FileManager.default.setAttributes([.modificationDate: now.addingTimeInterval(Double(i + 1))], ofItemAtPath: newer.path)
        }
        #expect(await read(dir) == "Last crash: none")
        #expect(await read(dir.appendingPathComponent("missing")) == "Last crash: unreadable")
    }

    @MainActor @Test func privacy() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        try Data(fixture().utf8).write(to: dir.appendingPathComponent("Revlimiter-a.ips"))
        let store = UsageStore()
        store.record(.codex, .failure(.notSetUp), at: now)
        #expect(store.recentErrors.isEmpty)
        store.record(.codex, .failure(.network(secret)), at: now)
        store.record(.codex, .failure(.formatChanged(secret)), at: now)
        let snapshot = ProviderSnapshot(provider: .codex, planBadge: secret, limits: [], fetchedAt: now, note: secret)
        store.record(.codex, .success(snapshot), at: now)
        let report = ProblemReport(version: "1.2.0", build: "15", system: "27.0.1, arm64", chinese: true, now: now,
                                   claudeEnabled: false, states: store.states, errors: store.recentErrors, crash: await read(dir))
        for value in secret.split(separator: " ") {
            #expect(!report.text.contains(value))
            #expect(!report.url.absoluteString.removingPercentEncoding!.contains(value))
        }
        #expect(report.text.contains("Codex network x1"))
        #expect(report.text.contains("Codex formatChanged x1"))
        #expect(report.text.contains("Claude  off"))
        #expect(report.text.contains("Gemini  waiting"))
        #expect(report.text.contains("using codex log, data 0 min old"))
    }

    @MainActor @Test func limit() throws {
        let store = UsageStore()
        for i in 0...50 { store.record(.codex, .failure(.http(400 + i)), at: now.addingTimeInterval(Double(i))) }
        #expect(store.recentErrors.count == 50)
        #expect(store.recentErrors.last?.code == "http 401")
        store.record(.codex, .failure(.formatChanged("codex.rate_limit.secondary_window")), at: now)
        let report = ProblemReport(version: "1.2.0", build: "15", system: "27.0.1, arm64", chinese: false, now: now.addingTimeInterval(86400),
                                   claudeEnabled: true, states: store.states, errors: store.recentErrors, crash: "Last crash 2026-12-29 14:08, version 1.2.0\nEXC_BREAKPOINT " + String(repeating: "🔧", count: 120))
        #expect(report.url.absoluteString.count <= 4000)
        #expect(report.text.contains("older omitted"))
        #expect(report.text.contains("http 450 x1"))
        let items = try #require(URLComponents(url: report.url, resolvingAgainstBaseURL: false)?.queryItems)
        #expect(items.last?.value == "What happened?\n\n\n```text\n\(report.text)\n```")
    }

    @MainActor @Test func fallback() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let auth = dir.appendingPathComponent("auth.json")
        try Data(#"{"tokens":{"access_token":"test-token","account_id":"acct-test"}}"#.utf8).write(to: auth)
        let http = CodexFakeHTTP()
        http.status = 401
        let provider = CodexProvider(http: http, authFile: auth, sessionsDir: dir, timeZone: .current)
        let store = UsageStore()
        do {
            _ = try await provider.fetch(now: now)
            Issue.record("Expected failure")
        } catch {
            store.record(.codex, .failure(error), at: now)
        }
        let line = #"{"timestamp":"2026-11-17T02:30:00Z","type":"event_msg","payload":{"type":"token_count","rate_limits":{"primary":{"used_percent":42,"window_minutes":10080,"resets_at":1794985208}}}}"#
        try Data((line + "\n").utf8).write(to: dir.appendingPathComponent("s.jsonl"))
        let snapshot = try await provider.fetch(now: now.addingTimeInterval(1))
        store.record(.codex, .success(snapshot), at: now.addingTimeInterval(1))
        #expect(store.recentErrors.map(\.code) == ["authExpired"])
        #expect(store.recentErrors.first?.count == 2)
        #expect(store.recentErrors.first?.date == now.addingTimeInterval(1))
        #expect(store.states[.codex]?.lastError == nil)
        #expect(store.states[.codex]?.consecutiveFailures == 0)
        let file = SnapshotFile(url: dir.appendingPathComponent("saved.json"))
        try file.save([.codex: snapshot])
        let saved = try #require(file.load()[.codex])
        #expect(saved.fallbackError == nil)
        #expect(saved.note == snapshot.note)
    }

    @MainActor @Test func states() {
        let store = UsageStore()
        let snapshot = ProviderSnapshot(provider: .codex, planBadge: nil, limits: [], fetchedAt: now, note: nil)
        store.restore([.codex: snapshot])
        func status(_ seconds: Double) -> String {
            ProblemReport.status(store.states[.codex], now: now.addingTimeInterval(seconds), off: false)
        }
        #expect(status(119) == "saved data, 1 min old")
        store.record(.codex, .failure(.network("agy")), at: now)
        #expect(status(120) == "failing x1, data 2 min old")
        store.record(.codex, .failure(.notSetUp), at: now)
        #expect(status(120) == "not set up")
        store.record(.codex, .success(snapshot), at: now)
        #expect(status(-100) == "ok, data 0 min old")
        store.record(.claude, .failure(.network("agy")), at: now)
        #expect(store.recentErrors.map(\.code) == ["network agy", "network agy"])
        #expect(ProblemReport.status(store.states[.claude], now: now, off: false) == "failing x1")
        #expect(ProblemReport.status(ProviderState(), now: now, off: false) == "not set up")
        #expect(ReportError(.codex, .outdatedTool, now)?.code == "outdatedTool")
        #expect(ReportError(.codex, .rateLimited(retryAfter: 10), now)?.code == "rateLimited")
        for source in ["codex.rate_limit", "codex.rate_limit.primary_window", "codex.rate_limit.secondary_window", "agy", "claude.sample"] {
            #expect(ReportError(.codex, .formatChanged(source), now)?.code == "formatChanged \(source)")
        }
    }

    @Test func samples() async throws {
        let dir = try folder()
        defer { try? FileManager.default.removeItem(at: dir) }
        let provider = ClaudeProvider(directory: dir)
        await #expect(throws: ProviderError.notSetUp) { try await provider.fetch(now: now) }
        try Data("{".utf8).write(to: dir.appendingPathComponent("a.json"))
        let file = dir.appendingPathComponent("b.json")
        func write(_ version: Int, _ windows: String) throws {
            try Data("{\"v\":\(version),\"sampled_at\":1798000000,\"rate_limits\":{\(windows)}}".utf8).write(to: file)
        }
        try write(2, "")
        await #expect(throws: ProviderError.formatChanged("claude.sample")) { try await provider.fetch(now: now) }
        try write(1, "")
        await #expect(throws: ProviderError.notSetUp) { try await provider.fetch(now: now) }
        try write(1, #""five_hour":{"used_percentage":42,"resets_at":1798000100}"#)
        let snapshot = try await provider.fetch(now: now)
        #expect(snapshot.limits.first?.percentUsed == 42)
    }
}
