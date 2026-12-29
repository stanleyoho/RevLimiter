import Foundation
import Testing
@testable import UsageCore

private struct PlanFixture {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let now = Date()
    var cli: URL { root.appendingPathComponent(".local/bin/claude") }
    func provider(timeout: Duration = .seconds(30)) -> ClaudeProvider {
        var plan = ClaudePlan(home: root, path: "")
        plan.timeout = timeout
        return ClaudeProvider(directory: root, plan: plan)
    }

    init() throws {
        try FileManager.default.createDirectory(at: cli.deletingLastPathComponent(), withIntermediateDirectories: true)
    }

    func sample() throws {
        let time = Int(now.timeIntervalSince1970)
        let json = """
        {"v":1,"sampled_at":\(time),"rate_limits":{"five_hour":{"used_percentage":37,"resets_at":\(time+100)}}}
        """
        try Data(json.utf8).write(to: root.appendingPathComponent("sample.json"))
    }

    func install(_ body: String) throws {
        let script = """
        #!/bin/sh
        [ "$*" = "auth status --json" ] || exit 2
        \(body)
        """
        try Data(script.utf8).write(to: cli)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: cli.path)
    }
}

@Suite(.serialized) struct ClaudePlanTests {
    @Test func ClaudePlanTransitions() async throws {
        let box = try PlanFixture()
        defer { try? FileManager.default.removeItem(at: box.root) }
        try box.sample()
        let provider = box.provider()
        let baseline = try await provider.fetch(now: box.now)
        #expect(baseline.planBadge == nil)
        for (value, expected) in [("max", "Max"), ("ultra", "Ultra"), ("pro", "Pro"), ("team", "Team"), ("enterprise", "Enterprise")] {
            try box.install(#"echo '{"loggedIn":true,"subscriptionType":"\#(value)"}'"#)
            let snapshot = try await provider.fetch(now: box.now)
            #expect(snapshot.planBadge == expected)
            #expect(snapshot.limits == baseline.limits)
            #expect(snapshot.fetchedAt == baseline.fetchedAt)
            if value == "pro" {
                try box.install(#"echo '{"loggedIn":false,"subscriptionType":"max"}'"#)
                let logout = try await provider.fetch(now: box.now)
                #expect(logout.planBadge == nil)
                #expect(logout.limits == baseline.limits)
                #expect(logout.fetchedAt == baseline.fetchedAt)
            }
        }
        let valid = #"echo '{"loggedIn":true,"subscriptionType":"max"}'"#
        try FileManager.default.removeItem(at: box.cli)
        let missing = try await provider.fetch(now: box.now)
        #expect(missing == baseline)
        for body in [
            valid + "\nexit 1",
            valid + "\n/bin/sleep 20",
            "echo broken",
            #"echo '{"loggedIn":true,"subscriptionType":"other"}'"#,
            #"echo '{"loggedIn":true}'"#,
            #"echo '{"loggedIn":1,"subscriptionType":"max"}'"#,
            #"echo '{"loggedIn":true,"subscriptionType":1}'"#,
            valid + "\n/usr/bin/yes ' ' | /usr/bin/head -c 70000"
        ] {
            try box.install(body)
            let slow = body.contains("/bin/sleep")
            let source = slow ? box.provider(timeout: .milliseconds(400)) : provider
            let start = ContinuousClock.now
            let result = try await source.fetch(now: box.now)
            if slow { #expect(ContinuousClock.now - start < .seconds(5)) }
            #expect(result.planBadge == nil)
            #expect(result.limits == baseline.limits)
            #expect(result.fetchedAt == baseline.fetchedAt)
        }
    }

    @Test func ClaudePlanRequiresUsage() async throws {
        let box = try PlanFixture()
        defer { try? FileManager.default.removeItem(at: box.root) }
        let marker = box.root.appendingPathComponent("called")
        try box.install("/usr/bin/touch '\(marker.path)'")
        await #expect(throws: ProviderError.notSetUp) { try await box.provider().fetch(now: box.now) }
        #expect(!FileManager.default.fileExists(atPath: marker.path))
    }

    @Test func ClaudePlanSearch() async throws {
        let box = try PlanFixture()
        defer { try? FileManager.default.removeItem(at: box.root) }
        let bin = box.root.appendingPathComponent("bin")
        try FileManager.default.createDirectory(at: box.cli, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
        let runner = bin.appendingPathComponent("private-interpreter")
        try FileManager.default.createSymbolicLink(atPath: runner.path, withDestinationPath: "/bin/sh")
        let target = box.root.appendingPathComponent("tool")
        let script = """
        #!/usr/bin/env private-interpreter
        echo '{"loggedIn":true,"subscriptionType":"team"}'
        """
        try Data(script.utf8).write(to: target)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: target.path)
        try FileManager.default.createSymbolicLink(at: bin.appendingPathComponent("claude"), withDestinationURL: target)
        let path = ProcessInfo.processInfo.environment["PATH"]
        var plan = ClaudePlan(home: box.root, path: bin.path)
        plan.timeout = .seconds(30)
        #expect(await plan.badge() == "Team")
        #expect(ProcessInfo.processInfo.environment["PATH"] == path)
    }

    @Test func ClaudePlanBackground() async throws {
        let box = try PlanFixture()
        defer { try? FileManager.default.removeItem(at: box.root) }
        try box.sample()
        let marker = box.root.appendingPathComponent("pid")
        for mode in ["success", "failure", "timeout", "cancel"] {
            let slow = mode == "timeout" || mode == "cancel"
            let end = slow ? "/bin/sleep 5" : (mode == "failure" ? "exit 1" : "exit 0")
            try box.install("""
            /bin/sleep 60 >/dev/null 2>&1 &
            echo $! > '\(marker.path)'
            echo '{"loggedIn":true,"subscriptionType":"max"}'
            \(end)
            """)
            let source = box.provider(timeout: mode == "timeout" ? .milliseconds(500) : .seconds(30))
            let task = Task { try await source.fetch(now: box.now) }
            let deadline = ContinuousClock.now + .seconds(30)
            while (try? Data(contentsOf: marker).isEmpty) != false && ContinuousClock.now < deadline {
                try await Task.sleep(for: .milliseconds(10))
            }
            if mode == "cancel" { task.cancel() }
            let snapshot = try await task.value
            #expect(snapshot.planBadge == (mode == "success" ? "Max" : nil))
            let pid = try #require(Int32(String(contentsOf: marker, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)))
            try FileManager.default.removeItem(at: marker)
            let until = ContinuousClock.now + .seconds(10)
            while kill(pid, 0) == 0 && ContinuousClock.now < until {
                try await Task.sleep(for: .milliseconds(10))
            }
            #expect(kill(pid, 0) == -1)
        }
    }

    @Test func ClaudePlanFailureClearsBadge() async throws {
        let box = try PlanFixture()
        defer { try? FileManager.default.removeItem(at: box.root) }
        try box.sample()
        try box.install(#"echo '{"loggedIn":true,"subscriptionType":"max"}'"#)
        var snapshot = try await box.provider().fetch(now: box.now)
        #expect(snapshot.planBadge == "Max")
        for id in [ProviderID.claude, .codex] {
            snapshot.provider = id
            var state = ProviderState(snapshot: snapshot, lastSuccess: snapshot.fetchedAt)
            state.apply(.failure(.notSetUp), at: box.now)
            #expect(state.snapshot?.planBadge == (id == .claude ? nil : "Max"))
            #expect(state.snapshot?.limits == snapshot.limits)
            #expect(state.snapshot?.fetchedAt == snapshot.fetchedAt)
            #expect(state.lastSuccess == snapshot.fetchedAt)
        }
    }
}
