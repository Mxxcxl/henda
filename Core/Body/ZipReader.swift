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

    // MARK: - Große Dateien stückweise

    private struct Info { let name: String; let method: Int; let compressed: Int; let size: Int; let offset: Int }

    /// Inhaltsverzeichnis, ohne das Archiv zu kopieren oder etwas zu entpacken.
    private static func directory(_ data: Data) -> [Info] {
        data.withUnsafeBytes { raw -> [Info] in
            func n(_ at: Int, _ count: Int) -> Int? {
                guard at >= 0, at + count <= raw.count else { return nil }
                return (0..<count).reduce(0) { $0 | Int(raw[at + $1]) << (8 * $1) }
            }
            var end = raw.count - 22
            let stop = max(0, end - 65_535)
            while end >= stop, n(end, 4) != 0x0605_4B50 { end -= 1 }
            guard end >= stop, let count = n(end + 10, 2), var p = n(end + 16, 4) else { return [] }
            var out: [Info] = []
            for _ in 0..<count {
                guard n(p, 4) == 0x0201_4B50, let flags = n(p + 8, 2), let method = n(p + 10, 2), let compressed = n(p + 20, 4), let size = n(p + 24, 4),
                      let nameLength = n(p + 28, 2), let extra = n(p + 30, 2), let comment = n(p + 32, 2), let offset = n(p + 42, 4),
                      p + 46 + nameLength <= raw.count else { break }
                let name = String(decoding: raw[(p + 46)..<(p + 46 + nameLength)], as: UTF8.self)
                if flags & 1 == 0 { out.append(Info(name: name, method: method, compressed: compressed, size: size, offset: offset)) }
                p += 46 + nameLength + extra + comment
            }
            return out
        }
    }

    public static func names(_ data: Data) -> [String] { isZip(data) ? directory(data).map(\.name) : [] }

    /// Größte passende Datei in Stücken entpacken. Die Datei liegt nie ganz im Speicher.
    public static func stream(_ data: Data, matching: (String) -> Bool, chunk: (UnsafeRawBufferPointer) -> Void) -> Bool {
        guard let entry = directory(data).filter({ matching($0.name) }).max(by: { $0.size < $1.size }) else { return false }
        return data.withUnsafeBytes { raw -> Bool in
            let p = entry.offset
            guard p + 30 <= raw.count else { return false }
            let start = p + 30 + (Int(raw[p + 26]) | Int(raw[p + 27]) << 8) + (Int(raw[p + 28]) | Int(raw[p + 29]) << 8)
            // Sehr große Exporte (ZIP64) nennen ihre Länge woanders; dann bis zum Ende des Datenstroms lesen.
            let length = min(entry.compressed, raw.count - start)
            guard start < raw.count, length > 0 else { return false }
            let source = UnsafeRawBufferPointer(rebasing: raw[start..<(start + length)])
            if entry.method == 0 {
                chunk(source)
                return true
            }
            guard entry.method == 8 else { return false }
            return inflate(source, chunk: chunk)
        }
    }

    private static func inflate(_ source: UnsafeRawBufferPointer, chunk: (UnsafeRawBufferPointer) -> Void) -> Bool {
        #if canImport(Compression)
        guard let input = source.bindMemory(to: UInt8.self).baseAddress else { return false }
        let capacity = 1 << 20
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: capacity)
        defer { buffer.deallocate() }
        let state = UnsafeMutablePointer<compression_stream>.allocate(capacity: 1)
        defer { state.deallocate() }
        guard compression_stream_init(state, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else { return false }
        defer { compression_stream_destroy(state) }
        state.pointee.src_ptr = input
        state.pointee.src_size = source.count
        while true {
            state.pointee.dst_ptr = buffer
            state.pointee.dst_size = capacity
            let status = compression_stream_process(state, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
            let written = capacity - state.pointee.dst_size
            if written > 0 { chunk(UnsafeRawBufferPointer(start: buffer, count: written)) }
            if status == COMPRESSION_STATUS_END { return true }
            guard status == COMPRESSION_STATUS_OK, written > 0 else { return false }
        }
        #else
        return false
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
