import Foundation
import Testing
import UsageCore

@Suite struct SingleInstanceTests {
    @Test func singleInstanceRejectsSecondAcquisitionAndReacquiresAfterRelease() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("instance.lock")

        do {
            guard case .acquired(let lock) = SingleInstanceLock.acquire(at: url) else {
                Issue.record("Expected the first acquisition to succeed")
                return
            }
            withExtendedLifetime(lock) {
                guard case .heldByAnother = SingleInstanceLock.acquire(at: url) else {
                    Issue.record("Expected the first acquisition to block a second lock")
                    return
                }
            }
        }

        #expect(FileManager.default.fileExists(atPath: url.path))
        guard case .acquired = SingleInstanceLock.acquire(at: url) else {
            Issue.record("Expected acquisition to succeed after releasing the first lock")
            return
        }
    }

    @Test func lockDuringSpawn() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: url) }
        let group = DispatchGroup()
        let stop = DispatchGroup()
        stop.enter()
        defer {
            stop.leave()
            group.wait()
        }
        for _ in 0..<4 {
            DispatchQueue.global().async(group: group) {
                while stop.wait(timeout: .now()) == .timedOut {
                    var pid: pid_t = 0
                    let command = strdup("/usr/bin/true")
                    defer { free(command) }
                    var arguments = [command, nil]
                    if posix_spawn(&pid, "/usr/bin/true", nil, nil, &arguments, nil) == 0 {
                        waitpid(pid, nil, 0)
                    }
                }
            }
        }
        for _ in 0..<2000 {
            guard case .acquired = SingleInstanceLock.acquire(at: url),
                  case .acquired = SingleInstanceLock.acquire(at: url) else {
                Issue.record("Lock remained held during spawn")
                return
            }
        }
    }

    @Test func singleInstanceCreatesMissingParent() {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let parent = directory.appendingPathComponent("nested", isDirectory: true)
        #expect(!FileManager.default.fileExists(atPath: parent.path))

        guard case .acquired = SingleInstanceLock.acquire(at: parent.appendingPathComponent("instance.lock")) else {
            Issue.record("Expected acquisition to create the missing parent")
            return
        }
        #expect(FileManager.default.fileExists(atPath: parent.path))
    }

    @Test func singleInstanceReportsUnwritableParentAsUnavailable() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o500])
        defer {
            try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            try? FileManager.default.removeItem(at: directory)
        }

        guard case .unavailable = SingleInstanceLock.acquire(at: directory.appendingPathComponent("instance.lock")) else {
            Issue.record("Expected an unwritable parent to make acquisition unavailable")
            return
        }
    }
}
