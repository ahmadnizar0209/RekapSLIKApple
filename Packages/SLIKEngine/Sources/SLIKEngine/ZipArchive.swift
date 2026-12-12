// Minimal zip write + read for the xlsx container and the read-back check.
// Own copy of the Rekap Rekening / PoC code (poc/swift ZipWriter.swift), unchanged except access levels
// and a size guard on reading.
import Foundation
#if canImport(Compression)
import Compression
#endif

/// Minimal ZIP container for the .xlsx parts (Detailed Design 5.4): deflate through Apple's
/// Compression framework (raw deflate), stored entries where Compression is not available
/// (Linux CI). CRC-32 computed here. `ZipReader` reads the result back for the verifier.
public struct ZipWriter {
    private var entries: [(name: String, data: Data)] = []

    public init() {}

    public mutating func add(_ name: String, _ text: String) { entries.append((name, Data(text.utf8))) }
    public mutating func add(_ name: String, _ data: Data) { entries.append((name, data)) }

    public func finish() -> Data {
        var out = Data()
        var central = Data()
        // Fixed timestamp 1980-01-01 00:00: the same workbook always gives the same bytes.
        let dosTime: UInt16 = 0, dosDate: UInt16 = 0x0021
        for e in entries {
            let crc = CRC32.checksum(e.data)
            let (method, payload) = ZipWriter.compress(e.data)
            let nameBytes = Data(e.name.utf8)
            let offset = UInt32(out.count)
            out.append(le32: 0x0403_4b50)
            out.append(le16: 20); out.append(le16: 0x0800)            // version, flags (UTF-8 names)
            out.append(le16: method); out.append(le16: dosTime); out.append(le16: dosDate)
            out.append(le32: crc); out.append(le32: UInt32(payload.count)); out.append(le32: UInt32(e.data.count))
            out.append(le16: UInt16(nameBytes.count)); out.append(le16: 0)
            out.append(nameBytes); out.append(payload)

            central.append(le32: 0x0201_4b50)
            central.append(le16: 20); central.append(le16: 20); central.append(le16: 0x0800)
            central.append(le16: method); central.append(le16: dosTime); central.append(le16: dosDate)
            central.append(le32: crc); central.append(le32: UInt32(payload.count)); central.append(le32: UInt32(e.data.count))
            central.append(le16: UInt16(nameBytes.count)); central.append(le16: 0); central.append(le16: 0)
            central.append(le16: 0); central.append(le16: 0); central.append(le32: 0); central.append(le32: offset)
            central.append(nameBytes)
        }
        let cdOffset = UInt32(out.count)
        out.append(central)
        out.append(le32: 0x0605_4b50)
        out.append(le16: 0); out.append(le16: 0)
        out.append(le16: UInt16(entries.count)); out.append(le16: UInt16(entries.count))
        out.append(le32: UInt32(central.count)); out.append(le32: cdOffset); out.append(le16: 0)
        return out
    }

    /// Returns (method, bytes): 8 = deflate, 0 = stored.
    static func compress(_ data: Data) -> (UInt16, Data) {
        #if canImport(Compression)
        guard data.count > 64 else { return (0, data) }
        let capacity = data.count + 1024
        var dst = [UInt8](repeating: 0, count: capacity)
        let n = data.withUnsafeBytes { src -> Int in
            compression_encode_buffer(&dst, capacity, src.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_ZLIB)
        }
        if n > 0 && n < data.count { return (8, Data(dst[0..<n])) }
        #endif
        return (0, data)
    }
}

/// Reads a ZIP written by `ZipWriter` (or Excel): entry names and their uncompressed bytes.
public enum ZipReader {
    public enum ZipError: Error, Sendable { case malformed, unsupportedMethod(UInt16), crcMismatch(String) }

    public static func entries(_ data: Data) throws -> [String: Data] {
        let b = [UInt8](data)
        func u16(_ i: Int) throws -> Int { guard i + 2 <= b.count else { throw ZipError.malformed }; return Int(b[i]) | Int(b[i + 1]) << 8 }
        func u32(_ i: Int) throws -> Int { guard i + 4 <= b.count else { throw ZipError.malformed }; return try u16(i) | (try u16(i + 2)) << 16 }
        var eocd = -1
        guard b.count >= 22 else { throw ZipError.malformed }
        var i = b.count - 22
        while i >= max(0, b.count - 66_000) {
            if b[i] == 0x50 && b[i + 1] == 0x4b && b[i + 2] == 0x05 && b[i + 3] == 0x06 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipError.malformed }
        let count = try u16(eocd + 10)
        var p = try u32(eocd + 16)
        var out: [String: Data] = [:]
        for _ in 0..<count {
            guard try u32(p) == 0x0201_4b50 else { throw ZipError.malformed }
            let method = UInt16(try u16(p + 10))
            let crc = UInt32(try u32(p + 16))
            let csize = try u32(p + 20), usize = try u32(p + 24)
            let nlen = try u16(p + 28), xlen = try u16(p + 30), clen = try u16(p + 32)
            let local = try u32(p + 42)
            guard p + 46 + nlen <= b.count else { throw ZipError.malformed }
            let name = String(decoding: b[(p + 46)..<(p + 46 + nlen)], as: UTF8.self)
            let lnlen = try u16(local + 26), lxlen = try u16(local + 28)
            let start = local + 30 + lnlen + lxlen
            guard start + csize <= b.count else { throw ZipError.malformed }
            let payload = Data(b[start..<(start + csize)])
            let content: Data
            switch method {
            case 0: content = payload
            case 8: content = try inflate(payload, size: usize)
            default: throw ZipError.unsupportedMethod(method)
            }
            if CRC32.checksum(content) != crc { throw ZipError.crcMismatch(name) }
            out[name] = content
            p += 46 + nlen + xlen + clen
        }
        return out
    }

    static func inflate(_ data: Data, size: Int) throws -> Data {
        #if canImport(Compression)
        guard size <= 512 * 1024 * 1024 else { throw ZipError.malformed }
        var dst = [UInt8](repeating: 0, count: max(size, 1))
        let n = data.withUnsafeBytes { src -> Int in
            compression_decode_buffer(&dst, dst.count, src.bindMemory(to: UInt8.self).baseAddress!, data.count, nil, COMPRESSION_ZLIB)
        }
        guard n == size else { throw ZipError.malformed }
        return Data(dst[0..<n])
        #else
        throw ZipError.unsupportedMethod(8)
        #endif
    }
}

/// CRC-32 (IEEE 802.3), as ZIP requires.
public enum CRC32 {
    static let table: [UInt32] = (0..<256).map { i -> UInt32 in
        var c = UInt32(i)
        for _ in 0..<8 { c = (c & 1) != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    public static func checksum(_ data: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        data.withUnsafeBytes { raw in
            for byte in raw.bindMemory(to: UInt8.self) { c = table[Int((c ^ UInt32(byte)) & 0xFF)] ^ (c >> 8) }
        }
        return c ^ 0xFFFF_FFFF
    }
}

extension Data {
    mutating func append(le16 v: UInt16) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
    mutating func append(le32 v: UInt32) { Swift.withUnsafeBytes(of: v.littleEndian) { append(contentsOf: $0) } }
}
