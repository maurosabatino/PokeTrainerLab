import Compression
import Foundation
import PTLLzma

/// A deliberately bounded reader for the publisher's UnityFS card bundles.
/// Reads the serialized type tree; does not execute game code or load Unity.
enum TCGLiveBundleError: Error, Equatable {
    case unsupported, malformed, tooLarge, decompressionFailed
}

struct LiveBytes {
    let data: Data
    var offset = 0
    var little = false

    mutating func take(_ n: Int) throws -> Data {
        guard n >= 0, offset >= 0, offset <= data.count, n <= data.count - offset else { throw TCGLiveBundleError.malformed }
        defer { offset += n }
        return data.subdata(in: offset ..< offset + n)
    }

    mutating func skip(_ n: Int) throws {
        guard n >= 0, offset >= 0, offset <= data.count, n <= data.count - offset else { throw TCGLiveBundleError.malformed }
        offset += n
    }

    mutating func align(_ n: Int) throws {
        try skip((n - offset % n) % n)
    }

    mutating func u8() throws -> UInt8 {
        try take(1)[0]
    }

    mutating func number(_ n: Int) throws -> UInt64 {
        let bytes = try take(n)
        if little {
            return bytes.enumerated().reduce(0) { $0 | UInt64($1.element) << ($1.offset * 8) }
        }
        return bytes.reduce(0) { ($0 << 8) | UInt64($1) }
    }

    mutating func uint16() throws -> UInt16 {
        try UInt16(number(2))
    }

    mutating func int32() throws -> Int {
        try Int(Int32(bitPattern: UInt32(number(4))))
    }

    mutating func uint32() throws -> Int {
        try Int(number(4))
    }

    mutating func uint64() throws -> Int {
        guard let value = try Int(exactly: number(8)) else { throw TCGLiveBundleError.tooLarge }
        return value
    }

    mutating func count(_ cap: Int) throws -> Int {
        let n = try int32()
        guard n >= 0, n <= cap else { throw TCGLiveBundleError.tooLarge }
        return n
    }

    mutating func cstring(max: Int = 1024) throws -> String {
        guard offset < data.count else { throw TCGLiveBundleError.malformed }
        let limit = min(data.count, offset + max + 1)
        guard let end = data[offset ..< limit].firstIndex(of: 0),
              let value = String(data: data[offset ..< end], encoding: .utf8) else { throw TCGLiveBundleError.malformed }
        offset = end + 1
        return value
    }

    mutating func string() throws -> String {
        let n = try count(4096)
        guard let value = try String(data: take(n), encoding: .utf8) else { throw TCGLiveBundleError.malformed }
        try align(4)
        return value
    }
}

struct TCGLiveTexture: Sendable {
    let width: Int
    let height: Int
    let format: Int
    let bytes: Data
}

struct TCGLiveMaterial: Codable, Hashable, Sendable {
    let name: String
    let front: String
    let whiteprint: String?
    let etch: String?
    let coldFoil: String?
    let composite: String?
    let effect: String
}

struct TCGLiveMaterialBundle: Sendable {
    let textures: [String: TCGLiveTexture]
    let materials: [String: TCGLiveMaterial]
}

enum TCGLiveBundleReader {
    private static let maximumFile = 16 * 1024 * 1024
    private static let maximumDecoded = 32 * 1024 * 1024
    private struct Block { let size: Int
        let compressed: Int
        let flags: Int
    }

    private struct Entry { let offset: Int
        let size: Int
        let name: String
    }

    static func decode(_ data: Data, selectedTextures: Set<String>? = nil) throws -> TCGLiveMaterialBundle {
        guard data.count <= maximumFile else { throw TCGLiveBundleError.tooLarge }
        let entries = try unpack(data)
        let serialized = entries.filter { !$0.key.hasSuffix(".resS") && !$0.key.hasSuffix(".resource") }
        guard serialized.count == 1, let file = serialized.first else { throw TCGLiveBundleError.unsupported }
        return try TCGLiveSerializedReader.readObjects(file.value, entries: entries, selectedTextures: selectedTextures)
    }

    private static func decompress(_ input: Data, size: Int, flags: Int) throws -> Data {
        guard size > 0, size <= maximumDecoded, !input.isEmpty else { throw TCGLiveBundleError.tooLarge }
        let method = flags & 0x3F
        if method == 0 {
            guard input.count == size else { throw TCGLiveBundleError.malformed }
            return input
        }
        var output = Data(count: size)
        let decoded: Int = output.withUnsafeMutableBytes { dest in
            input.withUnsafeBytes { source in
                guard let d = dest.bindMemory(to: UInt8.self).baseAddress,
                      let s = source.bindMemory(to: UInt8.self).baseAddress else { return 0 }
                switch method {
                case 1: return ptl_lzma_decode(s, source.count, d, dest.count) == 1 ? dest.count : 0
                case 2, 3: return compression_decode_buffer(d, dest.count, s, source.count, nil, COMPRESSION_LZ4_RAW)
                default: return 0
                }
            }
        }
        guard decoded == size else { throw TCGLiveBundleError.decompressionFailed }
        return output
    }

    private static func unpack(_ data: Data) throws -> [String: Data] {
        var reader = LiveBytes(data: data)
        guard try reader.cstring() == "UnityFS", try (reader.uint32()) == 8 else { throw TCGLiveBundleError.unsupported }
        _ = try reader.cstring()
        _ = try reader.cstring()
        guard try reader.uint64() == data.count else { throw TCGLiveBundleError.malformed }
        let compressedInfo = try reader.uint32()
        let infoSize = try reader.uint32()
        let flags = try reader.uint32()
        // Observed publisher flags: combined block/directory information and
        // padded block start; reject encrypted/unknown layout rather than guess.
        guard (flags & ~0x2FF) == 0, (flags & 0x100) == 0,
              compressedInfo > 0, infoSize > 0, infoSize <= 512 * 1024 else { throw TCGLiveBundleError.unsupported }
        try reader.align(16)
        let dataStart = reader.offset
        let info: Data
        if flags & 0x80 != 0 {
            guard compressedInfo <= data.count - dataStart else { throw TCGLiveBundleError.malformed }
            info = data.subdata(in: data.count - compressedInfo ..< data.count)
        } else {
            info = try reader.take(compressedInfo)
        }
        var directory = try LiveBytes(data: decompress(info, size: infoSize, flags: flags))
        try directory.skip(16)
        let blockCount = try directory.count(1024)
        var blocks: [Block] = []
        var total = 0
        for _ in 0 ..< blockCount {
            let size = try directory.uint32(), compressed = try directory.uint32(), flag = try Int(directory.uint16())
            guard size > 0, size <= maximumDecoded - total, compressed > 0 else { throw TCGLiveBundleError.tooLarge }
            total += size
            blocks.append(.init(size: size, compressed: compressed, flags: flag))
        }
        let entryCount = try directory.count(64)
        var entries: [Entry] = []
        for _ in 0 ..< entryCount {
            let offset = try directory.uint64(), size = try directory.uint64()
            _ = try directory.uint32()
            let name = try directory.cstring()
            guard !name.isEmpty, !name.contains("/"), !name.contains("\\"), offset <= total, size <= total - offset else {
                throw TCGLiveBundleError.malformed
            }
            entries.append(.init(offset: offset, size: size, name: name))
        }
        var previousEnd = 0
        for entry in entries.sorted(by: { $0.offset < $1.offset }) {
            guard entry.offset >= previousEnd else { throw TCGLiveBundleError.malformed }
            previousEnd = entry.offset + entry.size
        }
        if flags & 0x200 != 0 {
            try reader.align(16)
        }
        let payloadEnd = flags & 0x80 != 0 ? data.count - compressedInfo : data.count
        var payload = Data()
        payload.reserveCapacity(total)
        for block in blocks {
            try Task.checkCancellation()
            guard reader.offset <= payloadEnd, block.compressed <= payloadEnd - reader.offset else { throw TCGLiveBundleError.malformed }
            try payload.append(decompress(reader.take(block.compressed), size: block.size, flags: block.flags))
        }
        var result: [String: Data] = [:]
        for entry in entries {
            guard result[entry.name] == nil else { throw TCGLiveBundleError.malformed }
            result[entry.name] = payload.subdata(in: entry.offset ..< entry.offset + entry.size)
        }
        return result
    }
}
