import Darwin
import Foundation

struct ClaudePlan: Sendable {
    private static let gate = DispatchSemaphore(value: 1)
    let candidates: [String]
    var timeout: Duration = .seconds(2)

    init(home: URL, path: String) {
        candidates = [home.appendingPathComponent(".local/bin/claude").path]
            + path.split(separator: ":").filter { $0.hasPrefix("/") }.map { $0 + "/claude" }
            + ["/opt/homebrew/bin/claude", "/usr/local/bin/claude"]
    }

    private struct Status: Decodable {
        let loggedIn: Bool
        let subscriptionType: String
    }

    private static func acquire() -> Bool { gate.wait(timeout: .now()) == .success }

    func badge() async -> String? {
        guard Self.acquire() else { return nil }
        defer { Self.gate.signal() }
        guard let executable = candidates.first(where: FileManager.default.isExecutableFile) else { return nil }
        let output = Pipe()
        defer { output.fileHandleForReading.closeFile() }
        let fd = output.fileHandleForReading.fileDescriptor
        var actions: posix_spawn_file_actions_t?
        var attributes: posix_spawnattr_t?
        guard posix_spawn_file_actions_init(&actions) == 0 else { return nil }
        defer { posix_spawn_file_actions_destroy(&actions) }
        guard posix_spawnattr_init(&attributes) == 0 else { return nil }
        defer { posix_spawnattr_destroy(&attributes) }
        guard fcntl(fd, F_SETFL, O_NONBLOCK) == 0,
              posix_spawnattr_setflags(&attributes, Int16(POSIX_SPAWN_SETPGROUP | POSIX_SPAWN_CLOEXEC_DEFAULT)) == 0,
              posix_spawnattr_setpgroup(&attributes, 0) == 0,
              posix_spawn_file_actions_addopen(&actions, STDIN_FILENO, "/dev/null", O_RDONLY, 0) == 0,
              posix_spawn_file_actions_addopen(&actions, STDERR_FILENO, "/dev/null", O_WRONLY, 0) == 0,
              posix_spawn_file_actions_adddup2(&actions, output.fileHandleForWriting.fileDescriptor, STDOUT_FILENO) == 0
        else { return nil }
        let args = [executable, "auth", "status", "--json"].map { strdup($0) } + [nil]
        defer { args.forEach { free($0) } }
        var pid: pid_t = 0
        guard args.dropLast().allSatisfy({ $0 != nil }) else { return nil }
        let rc = posix_spawn(&pid, executable, &actions, &attributes, args, environ)
        guard rc == 0, pid > 1 else { return nil }
        output.fileHandleForWriting.closeFile()
        var status: Int32 = 0
        var reaped = false
        defer {
            if !reaped {
                kill(-pid, SIGKILL)
                while waitpid(pid, &status, 0) == -1 && errno == EINTR {}
            }
        }
        let deadline = ContinuousClock.now + timeout
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 8192)
        while ContinuousClock.now < deadline && !Task.isCancelled {
            let count = read(fd, &buffer, buffer.count)
            if count > 0 {
                data.append(contentsOf: buffer.prefix(count))
                guard data.count <= 65536 else { return nil }
                continue
            }
            if count == 0 && waitpid(pid, &status, WNOHANG) == pid {
                reaped = true
                guard status == 0,
                      let status = try? JSONDecoder().decode(Status.self, from: data),
                      status.loggedIn else { return nil }
                return ["max": "Max", "pro": "Pro", "team": "Team", "enterprise": "Enterprise"][status.subscriptionType]
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return nil
    }
}
