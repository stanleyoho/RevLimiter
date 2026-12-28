import Testing
import Foundation
@testable import UsageCore

@Suite struct ThresholdTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func snap(_ percent: Double, resetsAt: Date?, id: String = "five_hour") -> ProviderSnapshot {
        ProviderSnapshot(provider: .codex, planBadge: nil,
                         limits: [UsageLimit(id: id, label: "5-hour", group: .session,
                                             percentUsed: percent, resetsAt: resetsAt)],
                         fetchedAt: now, note: nil)
    }

    @Test func staleNoAlertDoesNotConsumeFreshAlert() {
        var tracker = ThresholdTracker()
        var snapshot = snap(96, resetsAt: now.addingTimeInterval(3600))
        snapshot.fetchedAt = now.addingTimeInterval(-121)
        #expect(tracker.alerts(for: snapshot, thresholds: [80, 95], now: now).isEmpty)
        #expect(tracker.fired.isEmpty)
        snapshot.fetchedAt = now.addingTimeInterval(-120)
        #expect(tracker.alerts(for: snapshot, thresholds: [80, 95], now: now).map(\.threshold) == [95])
    }

    @Test func resetDrift() {
        for delta in [61, 300, 301, 200] {
            var tracker = ThresholdTracker()
            for index in 0...3 {
                let reset = now.addingTimeInterval(Double(3600 + index * delta))
                let sample = snap(85, resetsAt: reset, id: "a|b")
                let alerts = tracker.alerts(for: sample, thresholds: [80], now: now)
                #expect(alerts.count == (index == 0 || delta == 301 ? 1 : 0))
            }
        }
    }

    @Test func driftBelowThreshold() {
        var tracker = ThresholdTracker()
        for (index, percent) in [85.0, 70, 85].enumerated() {
            let reset = now.addingTimeInterval(Double(3600 + index * 200))
            let alerts = tracker.alerts(for: snap(percent, resetsAt: reset), thresholds: [80], now: now)
            #expect(alerts.count == (index == 0 ? 1 : 0))
        }
    }

    @Test func moveAllThresholdsForOneLimit() {
        var tracker = ThresholdTracker()
        let reset = now.addingTimeInterval(3600)
        for id in ["a", "a|b"] {
            _ = tracker.alerts(for: snap(99, resetsAt: reset, id: id), thresholds: [80, 95], now: now)
        }
        _ = tracker.alerts(for: snap(99, resetsAt: nil, id: "a"), thresholds: [80], now: now)
        let moved = snap(70, resetsAt: reset.addingTimeInterval(-300), id: "a")
        _ = tracker.alerts(for: moved, thresholds: [80], now: now)
        #expect(tracker.fired == ["codex|a|1800003300|80", "codex|a|1800003300|95",
                                  "codex|a|b|1800003600|80", "codex|a|b|1800003600|95", "codex|a|none|80"])
    }

    @Test func firesOnce() {
        var t = ThresholdTracker()
        let reset = now.addingTimeInterval(3600)
        let first = t.alerts(for: snap(92, resetsAt: reset), thresholds: [80, 95], now: now)
        #expect(first.count == 1)
        #expect(first.first?.threshold == 80)
        #expect(first.first?.percent == 92)
        #expect(first.first?.limitLabel == "5-hour")
        #expect(first.first?.provider == .codex)
        #expect(first.first?.resetsAt == reset)
        #expect(t.alerts(for: snap(92, resetsAt: reset), thresholds: [80, 95], now: now).isEmpty)
    }

    @Test func jumpPastBoth() {
        var t = ThresholdTracker()
        let reset = now.addingTimeInterval(3600)
        let first = t.alerts(for: snap(96, resetsAt: reset), thresholds: [95, 80], now: now)
        #expect(first.map(\.threshold) == [95])
        #expect(t.alerts(for: snap(96, resetsAt: reset), thresholds: [80, 95], now: now).isEmpty)
        #expect(t.alerts(for: snap(97, resetsAt: reset), thresholds: [80, 95], now: now).isEmpty)
    }

    @Test func newWindowFiresAgain() {
        var t = ThresholdTracker()
        _ = t.alerts(for: snap(92, resetsAt: now.addingTimeInterval(3600)), thresholds: [80, 95], now: now)
        let again = t.alerts(for: snap(92, resetsAt: now.addingTimeInterval(3600 + 18000)),
                             thresholds: [80, 95], now: now)
        #expect(again.count == 1)
    }

    @Test func sameWindowJitterDoesNotRefire() {
        var t = ThresholdTracker()
        let boundary = now.addingTimeInterval(3600)  // exact minute boundary
        let a = boundary.addingTimeInterval(-0.02)
        let b = boundary.addingTimeInterval(0.98)
        #expect(t.alerts(for: snap(92, resetsAt: a), thresholds: [80, 95], now: now).count == 1)
        #expect(t.alerts(for: snap(92, resetsAt: b), thresholds: [80, 95], now: now).isEmpty)
    }

    @Test func nonFiniteResetIsSkipped() {
        var t = ThresholdTracker()
        for bad in [Date(timeIntervalSince1970: .infinity), Date(timeIntervalSince1970: 1e30)] {
            #expect(t.alerts(for: snap(92, resetsAt: bad), thresholds: [80, 95], now: now).isEmpty)
        }
        #expect(t.fired.isEmpty)
    }

    @Test func prunesOldKeys() {
        var t = ThresholdTracker()
        _ = t.alerts(for: snap(92, resetsAt: now.addingTimeInterval(60)), thresholds: [80, 95], now: now)
        #expect(t.fired.count == 1)
        let later = now.addingTimeInterval(2 * 86400)
        _ = t.alerts(for: snap(10, resetsAt: later.addingTimeInterval(3600)), thresholds: [80, 95], now: later)
        #expect(t.fired.isEmpty)
    }

    @Test func passedResetNeverFires() {
        var t = ThresholdTracker()
        for reset in [now.addingTimeInterval(-3 * 3600), now.addingTimeInterval(-2 * 86400), now] {
            for _ in 0..<3 {
                #expect(t.alerts(for: snap(92, resetsAt: reset), thresholds: [80, 95], now: now).isEmpty)
            }
        }
        #expect(t.fired.isEmpty)
    }

    @Test func belowThresholdAndNilResetKeys() {
        var t = ThresholdTracker()
        #expect(t.alerts(for: snap(79.9, resetsAt: nil), thresholds: [80, 95], now: now).isEmpty)
        #expect(t.alerts(for: snap(85, resetsAt: nil), thresholds: [80, 95], now: now).count == 1)
        #expect(t.fired == ["codex|five_hour|none|80"])
        let later = now.addingTimeInterval(10 * 86400)
        _ = t.alerts(for: snap(10, resetsAt: nil), thresholds: [80, 95], now: later)
        #expect(t.fired == ["codex|five_hour|none|80"])
    }

    @Test func legacyClaudeAlertKeyDoesNotPreventCodexAlert() throws {
        let legacyKey = "claude|five_hour|1800003600|80"
        let json = #"{"fired":["claude|five_hour|1800003600|80"]}"#
        var tracker = try JSONDecoder().decode(ThresholdTracker.self, from: Data(json.utf8))
        #expect(tracker.fired == [legacyKey])
        let snapshot = snap(85, resetsAt: now.addingTimeInterval(3600))
        let alerts = tracker.alerts(for: snapshot, thresholds: [80], now: now)
        #expect(alerts.map(\.provider) == [.codex])
        #expect(alerts.map(\.threshold) == [80])
        #expect(tracker.fired.contains(legacyKey))
        #expect(tracker.alerts(for: snapshot, thresholds: [80], now: now).isEmpty)
    }

    @Test func roundTripsThroughJSON() throws {
        var t = ThresholdTracker()
        _ = t.alerts(for: snap(92, resetsAt: now.addingTimeInterval(60)), thresholds: [80], now: now)
        let back = try JSONDecoder().decode(ThresholdTracker.self, from: JSONEncoder().encode(t))
        #expect(back == t)
    }
}
