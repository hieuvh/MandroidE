import Compression
import Foundation

// AVD ramdisks may contain concatenated legacy LZ4 streams and multiple newc archives.
// Merge their entries before wrapping a v0 boot image for Magisk's official boot_patch.sh.
public enum MagiskBootImage {
    public static func make(from ramdisk: Data) throws -> Data {
        let merged = try mergeCPIO(decompress(ramdisk))
        var header = Data(repeating: 0, count: 2048)
        header.replaceSubrange(0..<8, with: Data("ANDROID!".utf8))
        put(UInt32(merged.count), at: 16, into: &header)
        put(2048, at: 36, into: &header)
        var boot = header + merged
        let padding = (2048 - boot.count % 2048) % 2048
        boot.append(Data(repeating: 0, count: padding))
        return boot
    }

    static func decompress(_ input: Data) throws -> Data {
        let bytes = [UInt8](input)
        if input.starts(with: Data("070701".utf8)) || input.starts(with: Data("070702".utf8)) { return input }
        if input.starts(with: [0x1f, 0x8b]) { return try CompressedData.decompress(input, format: .gzip) }
        guard bytes.count >= 8, littleEndian(bytes, at: 0) == 0x184c2102 else {
            throw MandroidError.message("Unsupported ramdisk format. Expected CPIO, gzip, or legacy LZ4.")
        }
        var offset = 0
        var result = Data()
        while offset < bytes.count {
            guard offset + 4 <= bytes.count else { throw invalidArchive() }
            let size = littleEndian(bytes, at: offset); offset += 4
            if size == 0x184c2102 || size == 0 { continue }
            guard size <= 16_777_216, offset + Int(size) <= bytes.count else { throw invalidArchive() }
            var decoded = [UInt8](repeating: 0, count: 8_388_608)
            let count = decoded.withUnsafeMutableBufferPointer { destination in
                bytes.withUnsafeBufferPointer { source in
                    compression_decode_buffer(destination.baseAddress!, destination.count,
                                              source.baseAddress! + offset, Int(size), nil, COMPRESSION_LZ4_RAW)
                }
            }
            guard count > 0, result.count + count <= 134_217_728 else { throw invalidArchive() }
            result.append(contentsOf: decoded.prefix(count)); offset += Int(size)
        }
        return result
    }

    static func mergeCPIO(_ input: Data) throws -> Data {
        let bytes = [UInt8](input)
        var offset = 0
        var entries: [Data] = []
        var indices: [String: Int] = [:]
        var hasInit = false
        while offset < bytes.count {
            while offset < bytes.count && bytes[offset] == 0 { offset += 1 }
            if offset == bytes.count { break }
            let start = offset
            guard offset + 110 <= bytes.count,
                  ["070701", "070702"].contains(String(decoding: bytes[offset..<(offset + 6)], as: UTF8.self)),
                  let size = hex(bytes, at: offset + 54), let nameSize = hex(bytes, at: offset + 94),
                  nameSize > 0, nameSize < 4096 else { throw invalidArchive() }
            let nameStart = offset + 110, nameEnd = nameStart + nameSize
            guard nameEnd <= bytes.count, bytes[nameEnd - 1] == 0,
                  let name = String(bytes: bytes[nameStart..<(nameEnd - 1)], encoding: .utf8),
                  !name.hasPrefix("/"), !name.split(separator: "/").contains("..") else { throw invalidArchive() }
            let dataStart = aligned(nameEnd, to: 4)
            guard dataStart <= bytes.count, size <= bytes.count - dataStart else { throw invalidArchive() }
            offset = aligned(dataStart + size, to: 4)
            guard offset <= bytes.count else { throw invalidArchive() }
            if name == "TRAILER!!!" { continue }
            var normalized = name
            while normalized.hasPrefix("./") { normalized.removeFirst(2) }
            if normalized == "init" { hasInit = true }
            let entry = Data(bytes[start..<offset])
            if let index = indices[normalized] { entries[index] = entry }
            else { indices[normalized] = entries.count; entries.append(entry) }
        }
        guard hasInit else { throw MandroidError.message("The ramdisk does not contain init. Refusing to create a Magisk image.") }
        var merged = entries.reduce(into: Data()) { $0.append($1) }
        let fields: [UInt32] = [0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 11, 0]
        merged.append(Data(("070701" + fields.map { String(format: "%08x", $0) }.joined()).utf8))
        merged.append(Data("TRAILER!!!\0".utf8))
        merged.append(Data(repeating: 0, count: (4 - merged.count % 4) % 4))
        return merged
    }

    private static func hex(_ bytes: [UInt8], at offset: Int) -> Int? {
        Int(String(decoding: bytes[offset..<(offset + 8)], as: UTF8.self), radix: 16)
    }
    private static func aligned(_ value: Int, to boundary: Int) -> Int { (value + boundary - 1) / boundary * boundary }
    private static func littleEndian(_ bytes: [UInt8], at offset: Int) -> UInt32 {
        (0..<4).reduce(0) { $0 | UInt32(bytes[offset + $1]) << ($1 * 8) }
    }
    private static func put(_ value: UInt32, at offset: Int, into data: inout Data) {
        data.replaceSubrange(offset..<(offset + 4), with: (0..<4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) })
    }
    private static func invalidArchive() -> MandroidError { .message("The Android ramdisk is invalid or exceeds the size limit.") }
}
