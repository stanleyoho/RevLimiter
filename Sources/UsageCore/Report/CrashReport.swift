import Foundation

public enum CrashReport {
    private struct Header: Decodable {
        let bug_type: String?
        let bundleID: String?
        let app_version: String?
    }

    private struct Body: Decodable {
        struct Exception: Decodable { let type: String? }
        struct Image: Decodable { let CFBundleIdentifier: String? }
        struct Thread: Decodable { let frames: [Frame]? }
        struct Frame: Decodable {
            let imageIndex: Int?
            let inline: Bool?
            let symbol: String?
        }

        let captureTime: String
        let exception: Exception?
        let faultingThread: Int?
        let threads: [Thread]?
        let usedImages: [Image]?

        func function(_ bundle: String) -> String {
            guard let threads, let index = faultingThread, threads.indices.contains(index),
                  let frames = threads[index].frames, let images = usedImages else { return "unknown" }
            for frame in frames {
                guard frame.inline != true, let image = frame.imageIndex, images.indices.contains(image),
                      images[image].CFBundleIdentifier == bundle else { continue }
                guard let symbol = frame.symbol, !symbol.isEmpty, !symbol.contains("/"), !symbol.contains("@"),
                      symbol.rangeOfCharacter(from: .controlCharacters) == nil else { return "unknown" }
                let clipped = symbol.prefix(120)
                guard clipped.utf8.count <= 600 else { return "unknown" }
                return String(clipped)
            }
            return "unknown"
        }
    }

    private static func contents(_ url: URL) -> Data? {
        let descriptor = open(url.path, O_RDONLY | O_NOFOLLOW | O_NONBLOCK | O_CLOEXEC)
        guard descriptor >= 0 else { return nil }
        let file = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? file.close() }
        var info = stat()
        guard fstat(descriptor, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size <= 2_097_152 else { return nil }
        return try? file.read(upToCount: 2_097_153)
    }

    public static func read(directory: URL, bundle: String, version: String) async -> String {
        await Task.detached {
            let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentModificationDateKey]
            guard let files = try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: Array(keys))
            else { return "Last crash: unreadable" }
            let candidates = files.compactMap { file -> (URL, Date)? in
                let name = file.lastPathComponent
                guard name.hasPrefix("Revlimiter-"), name.hasSuffix(".ips"),
                      let info = try? file.resourceValues(forKeys: keys), info.isRegularFile == true,
                      info.isSymbolicLink == false, let size = info.fileSize, size <= 2_097_152,
                      let date = info.contentModificationDate else { return nil }
                return (file, date)
            }.sorted { $0.1 > $1.1 }
            let decoder = JSONDecoder()
            var result = "Last crash: none"
            for (offset, candidate) in candidates.prefix(20).enumerated() {
                guard let data = contents(candidate.0), data.count <= 2_097_152,
                      !data.isEmpty else {
                    if offset == 0 { result = "Last crash: unreadable" }
                    continue
                }
                let newline = data.firstIndex(of: 10) ?? data.endIndex
                let firstLine = data.prefix(upTo: newline)
                guard let header = try? decoder.decode(Header.self, from: firstLine) else {
                    if offset == 0, (try? JSONSerialization.jsonObject(with: firstLine, options: .fragmentsAllowed)) == nil {
                        result = "Last crash: unreadable"
                    }
                    continue
                }
                guard header.bug_type == "309", header.bundleID == bundle, header.app_version == version else { continue }
                guard let body = try? decoder.decode(Body.self, from: data.suffix(from: newline)),
                      let match = body.captureTime.prefixMatch(of: /^[0-9]{4}-[0-9]{2}-[0-9]{2} [0-9]{2}:[0-9]{2}/)
                else {
                    if offset == 0 { result = "Last crash: unreadable" }
                    continue
                }
                let raw = body.exception?.type ?? ""
                let type = raw.utf8.count <= 120 && raw.wholeMatch(of: /^[A-Z0-9_]+$/) != nil ? raw : "unknown"
                return "Last crash \(match.output), version \(version)\n\(type) \(body.function(bundle))"
            }
            return result
        }.value
    }
}
