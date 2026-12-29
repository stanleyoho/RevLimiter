import Darwin
import Foundation

struct ClaudePlan: Sendable {
    private static let gate = DispatchSemaphore(value: 1)
    private let candidates: [String]
    private let path: String
    var timeout: Duration = .seconds(2)

    init(home: URL, path: String) {
        self.path = path
        candidates = [home.appendingPathComponent(".local/bin/claude").path]
            + path.split(separator: ":").filter { $0.hasPrefix("/") }.map { $0 + "/claude" }

    }

    private struct Status: Decodable {
        let loggedIn: Bool
        let subscriptionType: String
    }

    private static func acquire() -> Bool { gate.wait(timeout: .now()) == .success }

    func badge() async -> String? {
        guard Self.acquire() else { return nil }
        defer { Self.gate.signal() }
        guard let executable = candidates.first(where: { path in
            var directory: ObjCBool = false
            let fm = FileManager.default
            return fm.fileExists(atPath: path, isDirectory: &directory) && !directory.boolValue && fm.isExecutableFile(atPath: path)
        }) else { return nil }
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
        let arguments: [String] = [executable, "auth", "status", "--json"]
        let args: [UnsafeMutablePointer<CChar>?] = arguments.map { strdup($0) } + [nil]
        defer { args.forEach { free($0) } }
        var pid: pid_t = 0
        guard args.dropLast().allSatisfy({ $0 != nil }) else { return nil }
        var environment = ProcessInfo.processInfo.environment
        let bin = URL(fileURLWithPath: executable).deletingLastPathComponent().path
        environment["PATH"] = [bin, path, "/usr/bin", "/bin"].filter { !$0.isEmpty }.joined(separator: ":")
        let entries: [String] = environment.map { "\($0.key)=\($0.value)" }
        let env: [UnsafeMutablePointer<CChar>?] = entries.map { strdup($0) } + [nil]
        defer { env.forEach { free($0) } }
        guard env.dropLast().allSatisfy({ $0 != nil }) else { return nil }
        let rc = posix_spawn(&pid, executable, &actions, &attributes, args, env)
        guard rc == 0, pid > 1 else { return nil }
        output.fileHandleForWriting.closeFile()
        var status: Int32 = 0
        var info = siginfo_t()
        func inspectChild() -> Bool {
            while waitid(P_PID, id_t(pid), &info, WEXITED | WNOWAIT | WNOHANG) != 0 {
                if errno != EINTR { return false }
            }
            return true
        }
        defer {
            if inspectChild() {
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
            if count == 0 && inspectChild() && info.si_pid == pid {
                guard info.si_code == CLD_EXITED, info.si_status == 0,
                      let status = try? JSONDecoder().decode(Status.self, from: data),
                      status.loggedIn else { return nil }
                return ["max": "Max", "ultra": "Ultra", "pro": "Pro", "team": "Team", "enterprise": "Enterprise"][status.subscriptionType]
            }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return nil
    }
}
