import Foundation

public protocol HTTPClient: Sendable {
    func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse)
}

public enum CommandError: Error, Equatable, Sendable {
    case exit(Int32, String)
    case timedOut
}

/// Runs an executable and returns stdout. Throws `CommandError.exit` on non-zero exit code.
public protocol CommandRunner: Sendable {
    func run(_ executable: String, _ arguments: [String], environment: [String: String], directory: URL?) throws -> Data
}

/// Refuses every redirect so custom headers (account id, CSRF token) never reach another URL;
/// the 3xx response is returned to the caller instead.
final class NoRedirectDelegate: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

public struct URLSessionHTTPClient: HTTPClient {
    private let session: URLSession

    public init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        session = URLSession(configuration: config, delegate: NoRedirectDelegate(), delegateQueue: nil)
    }

    public func send(_ request: URLRequest) async throws -> (Data, HTTPURLResponse) {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, http)
    }
}

/// Blocking; never call on the MainActor.
public struct ProcessCommandRunner: CommandRunner {
    private let timeout: TimeInterval

    public init(timeout: TimeInterval = 10) { self.timeout = timeout }

    public func run(_ executable: String, _ arguments: [String], environment: [String: String] = [:],
                    directory: URL? = nil) throws -> Data {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        process.currentDirectoryURL = directory
        process.standardInput = FileHandle.nullDevice
        let out = Pipe()
        let err = Pipe()
        process.standardOutput = out
        process.standardError = err
        let exited = DispatchSemaphore(value: 0)
        process.terminationHandler = { _ in exited.signal() }
        let deadline = DispatchTime.now() + timeout
        try process.run()

        // Drain stdout concurrently so large output cannot fill the pipe and deadlock the child.
        var streams = [out, err].map { pollfd(fd: $0.fileHandleForReading.fileDescriptor, events: Int16(POLLIN), revents: 0) }
        var output = [Data(), Data()]
        var buffer = [UInt8](repeating: 0, count: 65536)
        while streams.contains(where: { $0.fd >= 0 }) && DispatchTime.now() < deadline {
            let ready = poll(&streams, 2, 25)
            if ready < 0 && errno == EINTR { continue }
            guard ready >= 0 else { break }
            for index in streams.indices where streams[index].revents != 0 {
                let count = read(streams[index].fd, &buffer, buffer.count)
                if count > 0 {
                    output[index].append(contentsOf: buffer.prefix(count))
                } else if count == 0 || errno != EINTR {
                    streams[index].fd = -1
                }
            }
        }
        if exited.wait(timeout: deadline) == .timedOut {
            process.terminate()
            if exited.wait(timeout: .now() + 2) == .timedOut && process.isRunning {
                kill(process.processIdentifier, SIGKILL)
                _ = exited.wait(timeout: .now() + 0.5)
            }
            throw CommandError.timedOut
        }
        guard streams.allSatisfy({ $0.fd < 0 }) else { throw CommandError.timedOut }
        guard process.terminationStatus == 0 else {
            throw CommandError.exit(process.terminationStatus, String(decoding: output[1], as: UTF8.self))
        }
        return output[0]
    }
}

protocol LineRunner: Sendable {
    func run(_ path: String, _ arguments: [String], environment: [String: String], directory: URL,
             input: Data, matches: (Data) -> Bool) throws -> Data
}

struct ProcessLineRunner: LineRunner {
    var timeout: TimeInterval = 20
    var grace: TimeInterval = 5
    var killDelay: TimeInterval = 2

    func run(_ path: String, _ arguments: [String], environment: [String: String], directory: URL,
             input: Data, matches: (Data) -> Bool) throws -> Data {
        let process = Process()
        let stdin = Pipe()
        let stdout = Pipe()
        process.executableURL = URL(fileURLWithPath: path)
        process.arguments = arguments
        process.environment = ProcessInfo.processInfo.environment.merging(environment) { _, new in new }
        process.currentDirectoryURL = directory
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = FileHandle.nullDevice
        let writer = stdin.fileHandleForWriting
        let reader = stdout.fileHandleForReading
        guard fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1) == 0,
              fcntl(writer.fileDescriptor, F_SETFL, O_NONBLOCK) == 0,
              fcntl(reader.fileDescriptor, F_SETFL, O_NONBLOCK) == 0 else { throw ProviderError.network("pipe") }
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        try process.run()
        var answer: Data?
        let bufferSize = 65536
        var buffer = [UInt8](repeating: 0, count: bufferSize)
        defer {
            try? writer.close()
            let stop = ProcessInfo.processInfo.systemUptime + (answer == nil ? 0 : grace)
            while process.isRunning && ProcessInfo.processInfo.systemUptime < stop {
                _ = read(reader.fileDescriptor, &buffer, bufferSize)
                usleep(1000)
            }
            if process.isRunning {
                process.terminate()
                let killAt = ProcessInfo.processInfo.systemUptime + killDelay
                while process.isRunning && ProcessInfo.processInfo.systemUptime < killAt { usleep(5000) }
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
            }
            process.waitUntilExit()
        }
        try writer.write(contentsOf: input)
        var pending = Data()
        var total = 0
        while ProcessInfo.processInfo.systemUptime < deadline {
            let running = process.isRunning
            let count = read(reader.fileDescriptor, &buffer, bufferSize)
            if count == 0 { break }
            if count < 0 {
                let readError = errno
                if readError == EINTR { continue }
                if readError == EAGAIN && running {
                    usleep(5000)
                    continue
                }
                break
            }
            var offset = 0
            while offset < count {
                let newline = buffer[offset..<count].firstIndex(of: 10)
                let end = newline ?? count
                total += end - offset + (newline == nil ? 0 : 1)
                guard total <= 4 * 1024 * 1024 else { throw ProviderError.network("output") }
                pending.append(contentsOf: buffer[offset..<end])
                if newline != nil {
                    if matches(pending) {
                        answer = pending
                        return pending
                    }
                    pending.removeAll(keepingCapacity: true)
                }
                offset = end + 1
            }
        }
        throw ProviderError.network("response")
    }
}
