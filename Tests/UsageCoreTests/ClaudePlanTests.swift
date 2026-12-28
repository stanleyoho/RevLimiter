import Foundation
import Testing
@testable import UsageCore

private struct PlanFixture {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let now = Date()
    var cli: URL { root.appendingPathComponent(".local/bin/claude") }
    var provider: ClaudeProvider {
        var plan = ClaudePlan(home: root, path: "/usr/bin:/bin")
        plan.timeout = .milliseconds(400)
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

@Test func ClaudePlanTransitions() async throws {
    let box = try PlanFixture()
    defer { try? FileManager.default.removeItem(at: box.root) }
    try box.sample()
    let provider = box.provider
    for (value, expected) in [("max", "Max"), ("pro", "Pro"), ("team", "Team"), ("enterprise", "Enterprise")] {
        try box.install(#"echo '{"loggedIn":true,"subscriptionType":"\#(value)"}'"#)
        let snapshot = try await provider.fetch(now: box.now)
        #expect(snapshot.planBadge == expected)
        if value == "pro" {
            try box.install(#"echo '{"loggedIn":false,"subscriptionType":"max"}'"#)
            let logout = try await provider.fetch(now: box.now)
            #expect(logout.planBadge == nil)
        }
    }
    let valid = #"echo '{"loggedIn":true,"subscriptionType":"max"}'"#
    try FileManager.default.removeItem(at: box.cli)
    let baseline = try await provider.fetch(now: box.now)
    #expect(baseline.planBadge == nil)
    for body in [
        valid + "\nexit 1",
        valid + "\nsleep 5",
        "echo broken",
        #"echo '{"loggedIn":true,"subscriptionType":"other"}'"#,
        #"echo '{"loggedIn":true}'"#,
        #"echo '{"loggedIn":1,"subscriptionType":"max"}'"#,
        #"echo '{"loggedIn":true,"subscriptionType":1}'"#,
        valid + "\n/usr/bin/yes ' ' | /usr/bin/head -c 70000"
    ] {
        try box.install(body)
        let start = ContinuousClock.now
        let result = try await provider.fetch(now: box.now)
        #expect(ContinuousClock.now - start < .seconds(2))
        #expect(result.planBadge == nil)
        #expect(result.limits == baseline.limits)
        #expect(result.fetchedAt == baseline.fetchedAt)
    }
}

@Test func ClaudePlanRequiresUsage() async throws {
    let box = try PlanFixture()
    defer { try? FileManager.default.removeItem(at: box.root) }
    let marker = box.root.appendingPathComponent("called")
    try box.install("touch '\(marker.path)'")
    await #expect(throws: ProviderError.notSetUp) { try await box.provider.fetch(now: box.now) }
    #expect(!FileManager.default.fileExists(atPath: marker.path))
}
