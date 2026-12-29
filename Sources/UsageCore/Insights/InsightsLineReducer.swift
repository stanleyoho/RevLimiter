import Foundation

enum InsightsLineReducer {
    static func reduce(_ line: Data) -> Data {
        guard line.count > 1024 else { return line }
        return line.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
            guard let base = bytes.baseAddress else { return line }
            func quote(from offset: Int) -> Int? {
                guard offset < bytes.count, let hit = memchr(base + offset, 34, bytes.count - offset) else { return nil }
                return base.distance(to: UnsafeRawPointer(hit))
            }
            var output = Data()
            var copied = 0
            var cursor = 0
            while let opening = quote(from: cursor) {
                let start = opening + 1
                cursor = start
                while let end = quote(from: cursor) {
                    cursor = end + 1
                    var first = end
                    while first > start, bytes[first - 1] == 92 { first -= 1 }
                    if (end - first).isMultiple(of: 2) {
                        if end - start > 1024 {
                            output.append(contentsOf: bytes.bindMemory(to: UInt8.self)[copied..<start])
                            output.append(120)
                            copied = end
                        }
                        break
                    }
                }
                if cursor == start { break }
            }
            guard copied > 0 else { return line }
            output.append(contentsOf: bytes.bindMemory(to: UInt8.self)[copied...])
            return output
        }
    }
}
