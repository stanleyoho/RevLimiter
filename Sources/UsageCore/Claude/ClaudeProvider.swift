import Darwin
import Foundation

public struct ClaudeProvider: UsageProvider {
    public let id = ProviderID.claude
    public let directory: URL

    private let plan: ClaudePlan?

    public init(directory: URL) {
        let usage = SnapshotFile.defaultURL.deletingLastPathComponent().appendingPathComponent("claude-usage")
        let environment = ProcessInfo.processInfo.environment
        let plan = ClaudePlan(home: FileManager.default.homeDirectoryForCurrentUser, path: (environment["PATH"] ?? "") + ":/opt/homebrew/bin:/usr/local/bin")
        self.init(directory: directory, plan: directory.path == usage.path ? plan : nil)
    }

    init(directory: URL, plan: ClaudePlan?) {
        self.plan = plan
        self.directory = directory
    }

    public func removeUsageDirectory() throws -> Task<Void, any Error> {
        let retired = directory.deletingLastPathComponent().appendingPathComponent(UUID().uuidString)
        guard rename(directory.path, retired.path) == 0 else {
            let failure = errno
            if failure == ENOENT { return Task {} }
            throw POSIXError(POSIXErrorCode(rawValue: failure) ?? .EIO)
        }
        return Task.detached { try Self.delete(retired) }
    }

    private static func delete(_ retired: URL) throws {
        let deadline = ContinuousClock.now + .seconds(1)
        while true {
            do {
                try FileManager.default.removeItem(at: retired)
                return
            } catch {
                guard let cause = (error as NSError).userInfo[NSUnderlyingErrorKey] as? NSError,
                      cause.domain == NSPOSIXErrorDomain,
                      cause.code == Int(EPERM) || cause.code == Int(ENOTEMPTY),
                      ContinuousClock.now < deadline else { throw error }
                Thread.sleep(forTimeInterval: 0.005)
            }
        }
    }

    private func touchMarker() {
        let parent = open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard parent >= 0 else { return }
        defer { close(parent) }
        let marker = openat(parent, "active", O_WRONLY | O_CREAT | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC, 0o600)
        guard marker >= 0 else { return }
        defer { close(marker) }
        var info = stat()
        guard fstat(marker, &info) == 0, info.st_mode & S_IFMT == S_IFREG else { return }
        _ = futimes(marker, nil)
    }

    private struct Sample: Decodable {
        let v: Int
        let sampled_at: Double
        let rate_limits: Windows
    }

    private struct Windows: Decodable {
        let five: Window?
        let week: Window?

        enum CodingKeys: String, CodingKey { case five = "five_hour", week = "seven_day" }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            five = try? values.decode(Window.self, forKey: .five)
            week = try? values.decode(Window.self, forKey: .week)
        }
    }

    private struct Window: Decodable {
        let used_percentage: Double
        let resets_at: Double

        func valid(now: Double, duration: Int) -> Bool {
            (0...100).contains(used_percentage) && resets_at > 0 && resets_at <= now + Double(duration) + 3600
        }
    }

    public func fetch(now: Date) async throws(ProviderError) -> ProviderSnapshot {
        let fm = FileManager.default
        guard (try? directory.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]))?.isSymbolicLink == false,
              let files = try? fm.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        else { throw .notSetUp }
        touchMarker()
        var five: [(window: Window, time: Double)] = []
        var week: [(window: Window, time: Double)] = []
        var readable = false
        var decoded = false
        var latest: Double?
        let seconds = now.timeIntervalSince1970
        for file in files {
            let name = file.lastPathComponent
            let temporary = name.wholeMatch(of: /^\.[A-Za-z0-9-]+\.[0-9]+$/) != nil
            guard temporary || name.wholeMatch(of: /^[A-Za-z0-9-]+\.json$/) != nil,
                  let info = try? file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .contentModificationDateKey, .fileSizeKey]),
                  info.isRegularFile == true, info.isSymbolicLink == false else { continue }
            if let date = info.contentModificationDate, now.timeIntervalSince(date) > (temporary ? 3600 : 691200) {
                try? fm.removeItem(at: file)
                continue
            }
            guard !temporary, let size = info.fileSize, size <= 65536,
                  let data = try? Data(contentsOf: file), data.count <= 65536 else { continue }
            readable = true
            guard let sample = try? JSONDecoder().decode(Sample.self, from: data), sample.v == 1 else { continue }
            decoded = true
            guard sample.sampled_at > 0, sample.sampled_at <= seconds + 60 else { continue }
            let count = five.count + week.count
            if let value = sample.rate_limits.five, value.valid(now: seconds, duration: 18000) { five.append((value, sample.sampled_at)) }
            if let value = sample.rate_limits.week, value.valid(now: seconds, duration: 604800) { week.append((value, sample.sampled_at)) }
            if five.count + week.count > count { latest = max(latest ?? 0, sample.sampled_at) }
        }
        if readable && !decoded { throw .formatChanged("claude.sample") }
        guard let latest else { throw .notSetUp }
        var limits: [UsageLimit] = []
        func append(_ values: [(window: Window, time: Double)], key: String, label: String, group: LimitGroup, duration: Int) {
            guard let end = values.map(\.window.resets_at).max() else { return }
            let candidates = values.filter { end - $0.window.resets_at <= 60 }
            guard let newest = candidates.map(\.time).max(),
                  let winner = candidates.filter({ newest - $0.time <= 1800 })
                    .map(\.window).max(by: { $0.used_percentage < $1.used_percentage })
            else { return }
            limits.append(UsageLimit(id: key, label: label, group: group, percentUsed: winner.used_percentage,
                                     resetsAt: Date(timeIntervalSince1970: end), windowSeconds: duration))
        }
        if let lastFive = five.map(\.time).max(), latest - lastFive <= 1800 {
            append(five, key: "five_hour", label: String(localized: "5-hour"), group: .session, duration: 18000)
        }
        append(week, key: "seven_day", label: String(localized: "Weekly"), group: .weekly, duration: 604800)
        return ProviderSnapshot(provider: id, planBadge: await plan?.badge(), limits: limits, fetchedAt: Date(timeIntervalSince1970: latest), note: nil)
    }
}
