import Foundation
import Testing
@testable import UsageCore

struct GrokTests {
    let now = DateParsing.iso8601("2026-12-29T03:16:57.267+00:00")!
    let sample = #"{"config":{"creditUsagePercent":1.0,"currentPeriod":{"type":"USAGE_PERIOD_TYPE_WEEKLY","start":"2026-12-29T03:16:57.267+00:00","end":"2027-01-05T03:16:57.267+00:00"},"prepaidBalance":{"val":0},"isUnifiedBillingUser":true,"billingPeriodStart":"2026-12-29T03:16:57.267+00:00","billingPeriodEnd":"2027-01-05T03:16:57.267+00:00"},"subscription_tier":"SuperGrok"}"#

    func parse(_ result: String, at date: Date? = nil) throws -> ProviderSnapshot {
        try GrokParser.parse(Data("{\"id\":2,\"result\":\(result)}".utf8), now: date ?? now)
    }

    @Test func periods() throws {
        let snapshot = try parse(sample)
        #expect(snapshot.planBadge == "SuperGrok")
        let limit = try #require(snapshot.limits.first)
        #expect(limit.id == "grok-weekly")
        #expect(limit.group == .weekly)
        #expect(limit.percentUsed == 1)
        #expect(limit.windowSeconds == 604800)
        #expect(limit.resetsAt == now.addingTimeInterval(604800))
        let monthly = try parse(sample.replacingOccurrences(of: "WEEKLY", with: "MONTHLY"))
        #expect(monthly.limits.first?.id == "grok-monthly")
        #expect(monthly.limits.first?.group == .weekly)
        let zero = sample.replacingOccurrences(of: #""creditUsagePercent":1.0,"#, with: "")
        #expect(try parse(zero).limits.first?.percentUsed == 0)
        let noTier = zero.replacingOccurrences(of: #","subscription_tier":"SuperGrok""#, with: "")
        #expect(throws: ProviderError.noPlanUsage) { try parse(noTier) }
        for tier in ["SuperGrok Heavy", " SuperGrok ", ""] {
            #expect(throws: ProviderError.noPlanUsage) { try parse(zero.replacingOccurrences(of: "SuperGrok", with: tier)) }
        }
        for value in ["null", "true", "42", #""  ""#] {
            #expect(try parse(sample.replacingOccurrences(of: #""SuperGrok""#, with: value)).planBadge == nil)
        }
        #expect(try parse(sample.replacingOccurrences(of: #","subscription_tier":"SuperGrok""#, with: "")).planBadge == nil)
        #expect(try parse(sample.replacingOccurrences(of: "SuperGrok", with: " VIP ")).planBadge == "VIP")
        for (value, expected) in [("-1", 0.0), ("120", 100.0), ("32.5", 32.5)] {
            #expect(try parse(sample.replacingOccurrences(of: "1.0", with: value)).limits.first?.percentUsed == expected)
        }
    }

    @Test func invalidResponses() {
        for result in ["{}", #"{"config":null}"#, #"{"config":{}}"#, #"{"config":{"currentPeriod":null}}"#] {
            #expect(throws: ProviderError.noPlanUsage) { try parse(result) }
        }
        let invalid = ProviderError.formatChanged("grok")
        for value in ["true", "false", "null", #""1""#, "1e500"] {
            #expect(throws: invalid) { try parse(sample.replacingOccurrences(of: "1.0", with: value)) }
        }
        for key in ["start", "end", "WEEKLY", "2026-12-29T", "2027-01-05T"] {
            #expect(throws: invalid) { try parse(sample.replacingOccurrences(of: key, with: "unknown")) }
        }
        for field in ["start", "end", "type"] {
            #expect(throws: invalid) { try parse(sample.replacingOccurrences(of: field, with: "missing")) }
        }
        for end in ["2026-12-29", "2026-12-28"] {
            #expect(throws: invalid) { try parse(sample.replacingOccurrences(of: "2027-01-05", with: end)) }
        }
        for offset in [-1, 604800] {
            #expect(throws: invalid) { try parse(sample, at: now.addingTimeInterval(Double(offset))) }
        }
        for (code, message, expected) in [(-32000, "Authentication required!", ProviderError.authExpired),
                                           (-32000, "other", .network("grok")), (-32601, "", invalid),
                                           (-1, "Authentication required", .network("grok"))] {
            let data = Data("{\"error\":{\"code\":\(code),\"message\":\"\(message)\"}}".utf8)
            #expect(throws: expected) { try GrokParser.parse(data, now: now) }
        }
    }

    @Test(arguments: ["exit 1", "timeout", "hang", "stderr", "normal", "overflow"])
    func process(_ mode: String) async throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appendingPathComponent("fake")
        let script = """
        #!/bin/sh
        echo $$ > '\(dir.path)/pid'
        [ '\(mode)' = 'exit 1' ] && exit 1
        [ "$GROK_DISABLE_AUTOUPDATER" = 1 ] && [ "$PWD" = / ] && [ "$*" = 'agent --no-leader stdio' ] || exit 2
        read -r first
        read -r second
        echo "$first" | grep -q initialize || exit 3
        echo "$second" | grep -q _x.ai/billing || exit 4
        trap '' TERM
        [ '\(mode)' = timeout ] && exec /bin/sleep 10
        [ '\(mode)' = stderr ] && /bin/dd if=/dev/zero bs=65536 count=10 >&2
        [ '\(mode)' = overflow ] && /bin/dd if=/dev/zero bs=65536 count=68
        echo
        echo junk
        echo '{"id":"2","error":{}}'
        echo '{"method":"update"}'
        echo '{"id":2,"result":\(sample)}'
        echo '{"method":"update"}'
        [ '\(mode)' = hang ] && exec /bin/sleep 10
        cat >/dev/null
        exit 9
        """
        try script.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        let provider = GrokProvider(candidates: [file.path], runner: ProcessLineRunner(timeout: 1, grace: 0.1, killDelay: 0.1))
        if ["timeout", "exit 1", "overflow"].contains(mode) {
            await #expect(throws: ProviderError.network("grok")) { try await provider.fetch(now: now) }
        } else {
            let snapshot = try await provider.fetch(now: now)
            #expect(snapshot == (try parse(sample)))
        }
        let pid = try String(contentsOf: dir.appendingPathComponent("pid"), encoding: .utf8)
        let child = try #require(Int32(pid.trimmingCharacters(in: .whitespacesAndNewlines)))
        #expect(kill(child, 0) == -1)
    }

    @Test @MainActor func lifecycle() async throws {
        await #expect(throws: ProviderError.notSetUp) { try await GrokProvider(candidates: []).fetch(now: now) }
        let absent = GrokProvider(candidates: ["/bin/sh"], runner: LaunchFailure())
        await #expect(throws: ProviderError.network("grok")) { try await absent.fetch(now: now) }
        let choices: Set<ProviderID> = [.codex, .antigravity]
        for installed in [true, false] {
            let hidden = DisplayModel.hiddenProviders(choices, claudeEnabled: false, grokAvailable: installed)
            #expect(hidden.contains(.grok) == !installed)
            #expect(DisplayModel.allHidden(hidden) == !installed)
            #expect(DisplayModel.showsGlyph(showUsage: true, hidden: hidden) == !installed)
        }
        let store = UsageStore()
        store.restoreNextAttempts([.grok: now])
        #expect(store.states[.grok] == nil)
        #expect(BackoffPolicy.baseInterval(for: .grok) == 300)
        let snap = try parse(sample)
        var state = ProviderState(snapshot: snap, lastSuccess: now)
        #expect(!state.isStale(now: now.addingTimeInterval(660)))
        #expect(state.isStale(now: now.addingTimeInterval(661)))
        for error in [ProviderError.authExpired, .network("grok"), .notSetUp, .noPlanUsage] {
            state.apply(.success(snap), at: now)
            state.apply(.failure(error), at: now)
            #expect((state.snapshot == nil) == (error == .notSetUp || error == .noPlanUsage))
        }
        #expect(state.consecutiveFailures == 0)
    }

    private struct LaunchFailure: LineRunner {
        func run(_ path: String, _ arguments: [String], environment: [String: String], directory: URL,
                 input: Data, matches: (Data) -> Bool) throws -> Data {
            throw CocoaError(.fileNoSuchFile)
        }
    }

    private struct MissingPlan: UsageProvider {
        let id = ProviderID.grok
        func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot { throw .noPlanUsage }
    }

    @MainActor @Test func noPlanInterval() async {
        let store = UsageStore()
        let clock = PollerClock(now: { now }, sleep: { seconds in
            #expect(seconds == 300)
            throw CancellationError()
        })
        let poller = ProviderPoller(providers: [MissingPlan()], store: store, intervalProvider: { _, failures, _ in
            #expect(failures == 0)
            return 300
        }, staleAfter: nil, clock: clock)
        poller.start()
        defer { poller.stop() }
        for _ in 0..<100 where store.states[.grok]?.nextAttemptAt == nil {
            try? await Task.sleep(for: .milliseconds(5))
        }
        #expect(store.states[.grok]?.nextAttemptAt == now.addingTimeInterval(300))
    }
}
