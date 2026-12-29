import Foundation

public struct InsightsFileStamp: Equatable, Sendable {
    let inode: UInt64
    let size: Int64
    let modifiedSeconds: Int
    let modifiedNanoseconds: Int
    let changedSeconds: Int
    let changedNanoseconds: Int
}

public struct InsightsDirectoryEntry: Equatable, Sendable {
    public var url: URL
    public var isDirectory: Bool
    /// Symbolic links are never walked into, so a link loop cannot hang a scan.
    public var isSymbolicLink: Bool
    /// Only regular files are ever read: no links, sockets or pipes.
    public var isRegularFile: Bool
    public var stamp: InsightsFileStamp?
    public init(url: URL, isDirectory: Bool, isSymbolicLink: Bool = false, isRegularFile: Bool = true,
                stamp: InsightsFileStamp? = nil) {
        self.stamp = stamp
        self.url = url; self.isDirectory = isDirectory; self.isSymbolicLink = isSymbolicLink
        self.isRegularFile = isRegularFile
    }
}

/// The only door Insights uses to touch disk, so tests can run without real home folders.
public protocol InsightsFileSystem: Sendable {
    func listDirectory(_ url: URL) throws -> [InsightsDirectoryEntry]
    /// Calls `body` once per non-empty line; `body` returns false to stop early.
    /// Throws if the file cannot be read.
    func forEachLine(at url: URL, _ body: (Data) -> Bool) throws
}

public struct LocalInsightsFileSystem: InsightsFileSystem {
    private let chunkSize: Int

    public init(chunkSize: Int = 128 * 1024) { self.chunkSize = max(chunkSize, 1) }

    public func listDirectory(_ url: URL) throws -> [InsightsDirectoryEntry] {
        let urls = try FileManager.default.contentsOfDirectory(
            at: url, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles])
        return urls.map { child in
            var info = stat()
            guard lstat(child.path, &info) == 0 else {
                return InsightsDirectoryEntry(url: child, isDirectory: false, isRegularFile: false)
            }
            let type = info.st_mode & S_IFMT
            let stamp = InsightsFileStamp(inode: info.st_ino, size: info.st_size,
                                          modifiedSeconds: info.st_mtimespec.tv_sec,
                                          modifiedNanoseconds: info.st_mtimespec.tv_nsec,
                                          changedSeconds: info.st_ctimespec.tv_sec,
                                          changedNanoseconds: info.st_ctimespec.tv_nsec)
            return InsightsDirectoryEntry(url: child, isDirectory: type == S_IFDIR,
                                          isSymbolicLink: type == S_IFLNK, isRegularFile: type == S_IFREG,
                                          stamp: stamp)
        }
    }

    /// Streams the file in chunks (never memory-mapped, so a file truncated mid-scan cannot crash the app).
    public func forEachLine(at url: URL, _ body: (Data) -> Bool) throws {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        func allocate(_ size: Int) throws -> UnsafeMutableRawPointer {
            guard let pointer = mmap(nil, size, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANON, -1, 0),
                  pointer != MAP_FAILED else { throw POSIXError(.ENOMEM) }
            return pointer
        }
        var capacity = chunkSize
        var buffer = try allocate(capacity)
        defer { munmap(buffer, capacity) }
        var used = 0
        while true {
            if used == capacity {
                guard capacity <= Int.max / 2 else { throw POSIXError(.ENOMEM) }
                let larger = try allocate(capacity * 2)
                larger.copyMemory(from: buffer, byteCount: used)
                munmap(buffer, capacity)
                buffer = larger
                capacity *= 2
            }
            let count = read(handle.fileDescriptor, buffer + used, capacity - used)
            if count < 0 {
                let error = errno
                if error == EINTR { continue }
                throw POSIXError(POSIXErrorCode(rawValue: error) ?? .EIO)
            }
            if count == 0 {
                if used > 0 { _ = autoreleasepool { body(Data(bytes: buffer, count: used)) } }
                return
            }
            var cursor = used
            used += count
            var start = 0
            while cursor < used, let hit = memchr(buffer + cursor, 0x0A, used - cursor) {
                let end = buffer.distance(to: hit)
                if end > start {
                    let line = Data(bytes: buffer + start, count: end - start)
                    // Released per line so parsed conversation text does not pile up.
                    guard autoreleasepool(invoking: { body(line) }) else { return }
                }
                start = end + 1
                cursor = start
            }
            if start > 0 {
                used -= start
                if used > 0 { memmove(buffer, buffer + start, used) }
            }
        }
    }
}

/// Cheap byte search so lines that cannot matter are never JSON-parsed.
func lineContains(_ line: Data, _ needle: StaticString) -> Bool {
    line.withUnsafeBytes { hay in
        guard let h = hay.baseAddress else { return false }
        return memmem(h, hay.count, needle.utf8Start, needle.utf8CodeUnitCount) != nil
    }
}
