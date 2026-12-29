import Foundation

public struct GrokProvider: UsageProvider {
    public let id: ProviderID = .grok
    private let candidates: [String]
    private let runner: any LineRunner

    public init() {
        let home = FileManager.default.homeDirectoryForCurrentUser
        self.init(candidates: [home.appendingPathComponent(".grok/bin/grok").path,
                               home.appendingPathComponent(".local/bin/grok").path,
                               "/opt/homebrew/bin/grok", "/usr/local/bin/grok"])
    }

    init(candidates: [String], runner: any LineRunner = ProcessLineRunner()) {
        self.candidates = candidates
        self.runner = runner
    }

    public var isAvailable: Bool { AntigravityProvider.firstExecutable(candidates) != nil }

    public func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        guard let path = AntigravityProvider.firstExecutable(candidates) else { throw .notSetUp }
        let request = """
        {"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":1,"clientCapabilities":{}}}
        {"jsonrpc":"2.0","id":2,"method":"_x.ai/billing","params":{}}

        """
        let data: Data
        do {
            data = try runner.run(path, ["agent", "--no-leader", "stdio"],
                                  environment: ["GROK_DISABLE_AUTOUPDATER": "1"],
                                  directory: URL(fileURLWithPath: "/"), input: Data(request.utf8)) { line in
                let object = try? JSONSerialization.jsonObject(with: line) as? [String: Any]
                return object?["id"] as? NSNumber == 2
            }
        } catch { throw .network("grok") }
        return try GrokParser.parse(data, now: now)
    }
}

enum GrokParser {
    static func parse(_ data: Data, now: Date) throws(ProviderError) -> ProviderSnapshot {
        let invalid = ProviderError.formatChanged("grok")
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw invalid }
        if let error = object["error"] as? [String: Any] {
            if error["code"] as? Int == -32000,
               (error["message"] as? String)?.contains("Authentication required") == true { throw .authExpired }
            if error["code"] as? Int == -32601 { throw invalid }
            throw .network("grok")
        }
        guard let result = object["result"] as? [String: Any] else { throw invalid }
        guard let config = result["config"] as? [String: Any],
              let period = config["currentPeriod"] as? [String: Any] else { throw .noPlanUsage }
        guard let from = period["start"] as? String, let start = DateParsing.iso8601(from),
              let to = period["end"] as? String, let end = DateParsing.iso8601(to),
              start <= now, now < end else { throw invalid }
        let monthly: Bool
        switch period["type"] as? String {
        case "USAGE_PERIOD_TYPE_WEEKLY": monthly = false
        case "USAGE_PERIOD_TYPE_MONTHLY": monthly = true
        default: throw invalid
        }
        let tier = result["subscription_tier"] as? String
        let badge = tier?.trimmingCharacters(in: .whitespacesAndNewlines)
        let percent: Double
        if let value = config["creditUsagePercent"] {
            guard let number = value as? NSNumber, CFGetTypeID(number) != CFBooleanGetTypeID(),
                  number.doubleValue.isFinite else { throw invalid }
            percent = min(100, max(0, number.doubleValue))
        } else {
            guard tier == "SuperGrok" else { throw .noPlanUsage }
            percent = 0
        }
        let limit = UsageLimit(id: monthly ? "grok-monthly" : "grok-weekly",
                               label: monthly ? String(localized: "Monthly") : String(localized: "Weekly"),
                               group: .weekly, percentUsed: percent, resetsAt: end,
                               windowSeconds: Int(end.timeIntervalSince(start)))
        return ProviderSnapshot(provider: .grok, planBadge: badge == "" ? nil : badge,
                                limits: [limit], fetchedAt: now, note: nil)
    }
}
