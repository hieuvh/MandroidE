import Foundation
import CoreGraphics

public struct VideoDimensions: Equatable, Sendable {
    public let width: Int
    public let height: Int
    public init(width: Int, height: Int) { self.width = width; self.height = height }
}

public struct EncodedVideoPacket: Sendable {
    public let data: Data
    public let timestamp: UInt64
    public let isConfiguration: Bool
    public let isKeyFrame: Bool
    public init(data: Data, timestamp: UInt64, isConfiguration: Bool, isKeyFrame: Bool) {
        self.data = data; self.timestamp = timestamp; self.isConfiguration = isConfiguration; self.isKeyFrame = isKeyFrame
    }
}

public enum VideoStreamEvent: Sendable {
    case dimensions(VideoDimensions)
    case packet(EncodedVideoPacket)
}

// Internal wire format pinned to scrcpy 5.0.1; all integers use network byte order.
public enum DisplayProtocol {
    public enum Header: Equatable, Sendable {
        case session(VideoDimensions)
        case frame(size: Int, timestamp: UInt64, configuration: Bool, keyFrame: Bool)
    }
    public static func parseHeader(_ data: Data) throws -> Header {
        guard data.count == 12 else { throw MandroidError.message("Header video không hợp lệ.") }
        if data[data.startIndex] & 0x80 != 0 {
            let width = Int(data.bigEndianInteger(at: 4, count: 4))
            let height = Int(data.bigEndianInteger(at: 8, count: 4))
            guard (1...8192).contains(width), (1...8192).contains(height) else {
                throw MandroidError.message("Kích thước màn hình Android không hợp lệ.")
            }
            return .session(VideoDimensions(width: width, height: height))
        }
        let flags = data.bigEndianInteger(at: 0, count: 8)
        let size = Int(data.bigEndianInteger(at: 8, count: 4))
        guard (1...16_777_216).contains(size) else { throw MandroidError.message("Gói video vượt giới hạn dung lượng.") }
        return .frame(size: size, timestamp: flags & ((1 << 61) - 1),
                      configuration: flags & (1 << 62) != 0, keyFrame: flags & (1 << 61) != 0)
    }

    public static func key(code: UInt32, action: UInt8, meta: UInt32 = 0) -> Data {
        var data = Data([0, action]); data.appendBE(code); data.appendBE(UInt32(0)); data.appendBE(meta)
        return data
    }
    public static func text(_ text: String) -> Data {
        // scrcpy limits injected text to 300 UTF-8 bytes. Do not split a code point.
        var string = text
        while string.utf8.count > 300 { string.removeLast() }
        let bytes = Data(string.utf8)
        var data = Data([1]); data.appendBE(UInt32(bytes.count)); data.append(bytes)
        return data
    }
    public static func touch(x: Int, y: Int, dimensions: VideoDimensions, action: UInt8, pointerID: UInt64 = 0) -> Data {
        var data = Data([2, action]); data.appendBE(pointerID)
        appendPosition(x: x, y: y, dimensions: dimensions, into: &data)
        data.appendBE(UInt16(action == 1 ? 0 : 65535))
        data.appendBE(UInt32(0)); data.appendBE(UInt32(0))
        return data
    }
    public static func scroll(x: Int, y: Int, dimensions: VideoDimensions, horizontal: Double, vertical: Double) -> Data {
        var data = Data([3]); appendPosition(x: x, y: y, dimensions: dimensions, into: &data)
        for amount in [horizontal, vertical] {
            let scaled = Int16(clamping: Int((min(16, max(-16, amount)) / 16 * 32767).rounded()))
            data.appendBE(UInt16(bitPattern: scaled))
        }
        data.appendBE(UInt32(0)); return data
    }
    public static func clipboard(_ text: String, paste: Bool) -> Data {
        var value = text
        while value.utf8.count > 262_130 { value.removeLast() }
        let bytes = Data(value.utf8)
        var data = Data([9]); data.appendBE(UInt64(1)); data.append(paste ? 1 : 0)
        data.appendBE(UInt32(bytes.count)); data.append(bytes)
        return data
    }
    public static func getClipboard(cut: Bool = false) -> Data { Data([8, cut ? 2 : 1]) }
    public static func rotate() -> Data { Data([11]) }

    private static func appendPosition(x: Int, y: Int, dimensions: VideoDimensions, into data: inout Data) {
        data.appendBE(UInt32(clamping: min(max(0, x), max(0, dimensions.width - 1))))
        data.appendBE(UInt32(clamping: min(max(0, y), max(0, dimensions.height - 1))))
        data.appendBE(UInt16(clamping: dimensions.width)); data.appendBE(UInt16(clamping: dimensions.height))
    }

    public static func annexBNALUnits(_ data: Data) -> [Data] {
        data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
        var starts: [(marker: Int, payload: Int)] = []
        var index = 0
        while index + 2 < bytes.count {
            if bytes[index] == 0 && bytes[index + 1] == 0 {
                if bytes[index + 2] == 1 { starts.append((index, index + 3)); index += 3; continue }
                if index + 3 < bytes.count && bytes[index + 2] == 0 && bytes[index + 3] == 1 {
                    starts.append((index, index + 4)); index += 4; continue
                }
            }
            index += 1
        }
        return starts.enumerated().compactMap { index, start in
            let end = index + 1 < starts.count ? starts[index + 1].marker : bytes.count
            return end > start.payload ? data.subdata(in: start.payload..<end) : nil
        }
        }
    }
}

// If the decoder falls behind, discard dependent frames until the next IDR.
// Dropping isolated H.264 delta frames would corrupt the following frames.
public struct VideoFrameGate: Sendable {
    public private(set) var awaitingKeyFrame = true
    public init() {}
    public mutating func accepts(_ packet: EncodedVideoPacket, rendererReady: Bool) -> Bool {
        if packet.isConfiguration { return true }
        guard rendererReady else { awaitingKeyFrame = true; return false }
        guard !awaitingKeyFrame || packet.isKeyFrame else { return false }
        awaitingKeyFrame = false
        return true
    }
}

public enum UserRotation {
    public static func lockedValue(_ output: String) -> Int? {
        let fields = output.split(whereSeparator: \.isWhitespace)
        guard fields.count == 2, fields[0] == "lock", let value = Int(fields[1]), (0...3).contains(value) else { return nil }
        return value
    }
}

public enum ScreenCoordinates {
    public static func contentRect(in bounds: CGRect, dimensions: VideoDimensions) -> CGRect {
        guard dimensions.width > 0, dimensions.height > 0 else { return .zero }
        let scale = min(bounds.width / CGFloat(dimensions.width), bounds.height / CGFloat(dimensions.height))
        let size = CGSize(width: CGFloat(dimensions.width) * scale, height: CGFloat(dimensions.height) * scale)
        return CGRect(x: bounds.midX - size.width / 2, y: bounds.midY - size.height / 2, width: size.width, height: size.height)
    }
    // AppKit view uses flipped coordinates: (0, 0) is the top-left of the view.
    public static func androidPoint(_ point: CGPoint, bounds: CGRect, dimensions: VideoDimensions) -> (x: Int, y: Int)? {
        let rect = contentRect(in: bounds, dimensions: dimensions)
        guard rect.width > 0, rect.height > 0, rect.contains(point) else { return nil }
        return (min(dimensions.width - 1, max(0, Int((point.x - rect.minX) / rect.width * CGFloat(dimensions.width)))),
                min(dimensions.height - 1, max(0, Int((point.y - rect.minY) / rect.height * CGFloat(dimensions.height)))))
    }
}

extension Data {
    mutating func appendBE<T: FixedWidthInteger>(_ value: T) {
        var value = value.bigEndian
        Swift.withUnsafeBytes(of: &value) { append(contentsOf: $0) }
    }
    func bigEndianInteger(at offset: Int, count: Int) -> UInt64 {
        (0..<count).reduce(0) { ($0 << 8) | UInt64(self[startIndex + offset + $1]) }
    }
}
