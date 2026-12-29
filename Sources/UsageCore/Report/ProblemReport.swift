import Foundation

extension ProviderID {
    var reportName: String {
        switch self {
        case .claude: "Claude"
        case .codex: "Codex"
        case .antigravity: "Gemini"
        case .grok: "Grok"
        }
    }
}

public struct ReportError: Sendable {
    let provider: ProviderID
    let date: Date
    let code: String
    var count = 1

    init?(_ provider: ProviderID, _ error: ProviderError, _ date: Date) {
        self.provider = provider
        self.date = date
        let sources = ["codex.rate_limit", "codex.rate_limit.primary_window", "codex.rate_limit.secondary_window", "agy", "claude.sample", "grok"]
        switch error {
        case .notSetUp: return nil
        case .authExpired: code = "authExpired"
        case .outdatedTool: code = "outdatedTool"
        case .rateLimited: code = "rateLimited"
        case .noPlanUsage: code = "noPlanUsage"
        case .http(let status): code = "http \(status)"
        case .network(let source): code = sources.contains(source) ? "network \(source)" : "network"
        case .formatChanged(let source): code = sources.contains(source) ? "formatChanged \(source)" : "formatChanged"
        }
    }
}

public struct ProblemReport: Sendable {
    public let text: String
    public let url: URL

    public init(version: String, build: String, system: String, chinese: Bool, now: Date,
                claudeEnabled: Bool, states: [ProviderID: ProviderState], errors: [ReportError], crash: String) {
        let services = ProviderID.allCases.map { id in
            let status = Self.status(states[id], now: now, off: id == .claude && !claudeEnabled)
            return id.reportName.padding(toLength: 8, withPad: " ", startingAt: 0) + status
        }
        let header = "Revlimiter \(version) (\(build))\nmacOS \(system), \(chinese ? "zh-Hant" : "en")\n\n" + services.joined(separator: "\n")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        let lines = errors.sorted { $0.date > $1.date }.map { error in
            formatter.dateFormat = Calendar.current.isDate(error.date, inSameDayAs: now) ? "HH:mm" : "MM-dd HH:mm"
            return "\(formatter.string(from: error.date)) \(error.provider.reportName) \(error.code) x\(error.count)"
        }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
        func encode(_ value: String) -> String {
            value.addingPercentEncoding(withAllowedCharacters: allowed)!
        }
        let title = encode("Problem report: Revlimiter \(version)")
        var remaining = lines[...]
        while true {
            var section = lines.isEmpty ? "Recent errors: none" : "Recent errors (since launch)"
            for line in remaining { section += "\n" + line }
            if remaining.count < lines.count { section += "\n(+\(lines.count - remaining.count) older omitted)" }
            let preview = "\(header)\n\n\(section)\n\n\(crash)"
            let body = encode("What happened?\n\n\n```text\n\(preview)\n```")
            let link = "https://github.com/stanleyoho/revlimiter/issues/new?title=\(title)&body=\(body)"
            if link.count <= 4000 || remaining.isEmpty {
                text = preview
                url = URL(string: link)!
                return
            }
            remaining = remaining.dropLast()
        }
    }

    static func status(_ state: ProviderState?, now: Date, off: Bool) -> String {
        if off { return "off" }
        guard let state else { return "waiting" }
        if state.lastError == .notSetUp { return "not set up" }
        if state.lastError == .noPlanUsage { return "no plan usage" }
        let failure = "failing x\(state.consecutiveFailures)"
        guard let snapshot = state.snapshot else { return state.lastError == nil ? "not set up" : failure }
        let age = "\(Int(max(0, now.timeIntervalSince(snapshot.fetchedAt)) / 60)) min old"
        if state.lastError != nil { return "\(failure), data \(age)" }
        if snapshot.provider == .codex && snapshot.note != nil { return "using codex log, data \(age)" }
        if state.isRestored { return "saved data, \(age)" }
        return "ok, data \(age)"
    }
}
