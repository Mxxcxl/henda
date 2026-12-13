import Foundation
#if canImport(Compression)
import Compression
#endif

/// Minimaler ZIP-Leser für DNA-Rohdaten (AncestryDNA liefert eine ZIP).
/// Unterstützt „stored“ und „deflate“ ohne Verschlüsselung und ohne ZIP64.
public enum ZipReader {
    public struct Entry: Sendable {
        public let name: String
        public let data: Data
    }

    public static func isZip(_ data: Data) -> Bool {
        data.count >= 4 && data.prefix(4).elementsEqual([0x50, 0x4B, 0x03, 0x04])
    }

    private static func u16(_ bytes: [UInt8], _ at: Int) -> Int? {
        guard at >= 0, at + 2 <= bytes.count else { return nil }
        return Int(bytes[at]) | Int(bytes[at + 1]) << 8
    }

    private static func u32(_ bytes: [UInt8], _ at: Int) -> Int? {
        guard at >= 0, at + 4 <= bytes.count else { return nil }
        return Int(bytes[at]) | Int(bytes[at + 1]) << 8 | Int(bytes[at + 2]) << 16 | Int(bytes[at + 3]) << 24
    }

    /// Alle lesbaren Dateien (ohne Ordner). Nicht unterstützte Einträge werden übersprungen.
    public static func entries(_ data: Data, maxUncompressed: Int = 200_000_000) -> [Entry] {
        let bytes = [UInt8](data)
        // End of Central Directory rückwärts suchen (Kommentar bis 64 KB).
        var eocd: Int?
        var i = bytes.count - 22
        let stop = max(0, bytes.count - 22 - 65_535)
        while i >= stop {
            if bytes[i] == 0x50, bytes[i + 1] == 0x4B, bytes[i + 2] == 0x05, bytes[i + 3] == 0x06 {
                eocd = i
                break
            }
            i -= 1
        }
        guard let end = eocd, let count = u16(bytes, end + 10), var p = u32(bytes, end + 16) else { return [] }

        var out: [Entry] = []
        for _ in 0..<count {
            guard u32(bytes, p) == 0x0201_4B50,
                  let flags = u16(bytes, p + 8),
                  let method = u16(bytes, p + 10),
                  let compressed = u32(bytes, p + 20),
                  let size = u32(bytes, p + 24),
                  let nameLen = u16(bytes, p + 28),
                  let extraLen = u16(bytes, p + 30),
                  let commentLen = u16(bytes, p + 32),
                  let local = u32(bytes, p + 42),
                  p + 46 + nameLen <= bytes.count else { break }
            let name = String(decoding: bytes[(p + 46)..<(p + 46 + nameLen)], as: UTF8.self)
            p += 46 + nameLen + extraLen + commentLen

            let encrypted = flags & 1 == 1
            guard !name.hasSuffix("/"), !encrypted, size <= maxUncompressed,
                  u32(bytes, local) == 0x0403_4B50,
                  let localName = u16(bytes, local + 26),
                  let localExtra = u16(bytes, local + 28) else { continue }
            let start = local + 30 + localName + localExtra
            guard start + compressed <= bytes.count else { continue }
            let payload = Array(bytes[start..<(start + compressed)])

            switch method {
            case 0:
                out.append(Entry(name: name, data: Data(payload)))
            case 8:
                if let inflated = inflate(payload, expectedSize: size) {
                    out.append(Entry(name: name, data: inflated))
                }
            default:
                continue
            }
        }
        return out
    }

    /// Rohes DEFLATE (RFC 1951) entpacken.
    static func inflate(_ input: [UInt8], expectedSize: Int) -> Data? {
        #if canImport(Compression)
        guard expectedSize > 0 else { return Data() }
        var output = [UInt8](repeating: 0, count: expectedSize)
        let written = output.withUnsafeMutableBufferPointer { dst -> Int in
            input.withUnsafeBufferPointer { src -> Int in
                guard let d = dst.baseAddress, let s = src.baseAddress else { return 0 }
                return compression_decode_buffer(d, expectedSize, s, input.count, nil, COMPRESSION_ZLIB)
            }
        }
        guard written == expectedSize else { return nil }
        return Data(output)
        #else
        return nil
        #endif
    }

    /// Größte .txt/.csv-Datei des Archivs (typisch für DNA-Rohdaten).
    public static func largestTextFile(_ data: Data) -> Entry? {
        entries(data)
            .filter { entry in
                let lower = entry.name.lowercased()
                return (lower.hasSuffix(".txt") || lower.hasSuffix(".csv") || lower.hasSuffix(".tsv")) && !lower.contains("__macosx")
            }
            .max { $0.data.count < $1.data.count }
    }
}
