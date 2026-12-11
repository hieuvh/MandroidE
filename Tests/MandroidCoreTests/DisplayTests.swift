import CoreGraphics
import Foundation
import Testing
@testable import MandroidCore

@Suite("Embedded display protocol and input mapping")
struct DisplayTests {
    private func bytes(_ hex: String) -> Data {
        Data(hex.split(separator: " ").map { UInt8($0, radix: 16)! })
    }
    @Test func decodesSessionConfigKeyFrameAndTimestampHeaders() throws {
        #expect(try DisplayProtocol.parseHeader(bytes("80 00 00 00 00 00 04 38 00 00 07 80")) == .session(VideoDimensions(width: 1080, height: 1920)))
        #expect(try DisplayProtocol.parseHeader(bytes("40 00 00 00 00 00 00 00 00 00 00 64")) == .frame(size: 100, timestamp: 0, configuration: true, keyFrame: false))
        #expect(try DisplayProtocol.parseHeader(bytes("20 00 00 00 00 00 27 10 00 00 04 00")) == .frame(size: 1024, timestamp: 10_000, configuration: false, keyFrame: true))
        #expect(throws: (any Error).self) { try DisplayProtocol.parseHeader(Data(repeating: 0, count: 11)) }
        #expect(throws: (any Error).self) { try DisplayProtocol.parseHeader(bytes("00 00 00 00 00 00 00 00 ff ff ff ff")) }
        #expect(throws: (any Error).self) { try DisplayProtocol.parseHeader(bytes("80 00 00 00 00 00 00 00 00 00 07 80")) }
    }
    @Test func serializesTouchAndKeyboardInServerByteOrder() {
        let size = VideoDimensions(width: 1080, height: 1920)
        let down = DisplayProtocol.touch(x: 540, y: 960, dimensions: size, action: 0)
        #expect(down == bytes("02 00 00 00 00 00 00 00 00 00 00 00 02 1c 00 00 03 c0 04 38 07 80 ff ff 00 00 00 00 00 00 00 00"))
        #expect(DisplayProtocol.touch(x: 540, y: 960, dimensions: size, action: 1)[22..<24] == bytes("00 00"))
        #expect(DisplayProtocol.key(code: 66, action: 0, meta: 0x1000) == bytes("00 00 00 00 00 42 00 00 00 00 00 00 10 00"))
        #expect(DisplayProtocol.rotate() == Data([11]))
    }
    @Test func mapsLetterboxedPortraitAndRotatedLandscapeWithoutOffset() {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)
        let portrait = VideoDimensions(width: 1080, height: 1920)
        let rect = ScreenCoordinates.contentRect(in: bounds, dimensions: portrait)
        #expect(abs(rect.width - 337.5) < 0.01)
        #expect(ScreenCoordinates.androidPoint(CGPoint(x: 100, y: 300), bounds: bounds, dimensions: portrait) == nil)
        let center = ScreenCoordinates.androidPoint(CGPoint(x: 400, y: 300), bounds: bounds, dimensions: portrait)
        #expect(center?.x == 540); #expect(center?.y == 960)
        let top = ScreenCoordinates.androidPoint(CGPoint(x: rect.minX, y: 0), bounds: bounds, dimensions: portrait)
        #expect(top?.x == 0); #expect(top?.y == 0)
        let landscape = VideoDimensions(width: 1920, height: 1080)
        let rotated = ScreenCoordinates.androidPoint(CGPoint(x: 400, y: 300), bounds: bounds, dimensions: landscape)
        #expect(rotated?.x == 960); #expect(rotated?.y == 540)
    }
    @Test func parsesBothAnnexBStartCodeLengthsWithoutEatingNALPayloads() {
        let encoded = bytes("00 00 00 01 67 42 00 1f 00 00 01 68 ce 06 e2 00 00 00 01 65 88 84")
        #expect(DisplayProtocol.annexBNALUnits(encoded) == [bytes("67 42 00 1f"), bytes("68 ce 06 e2"), bytes("65 88 84")])
        #expect(DisplayProtocol.annexBNALUnits(Data()).isEmpty)
        #expect(DisplayProtocol.annexBNALUnits(bytes("01 02 03")).isEmpty)
    }
    @Test func clipboardPreservesUnicodeAndCapsPayloadWithoutBreakingUTF8() {
        let text = "Xin chào Android 🇻🇳"
        let packet = DisplayProtocol.clipboard(text, paste: true)
        #expect(packet.first == 9); #expect(packet[9] == 1)
        #expect(packet.bigEndianInteger(at: 10, count: 4) == UInt64(text.utf8.count))
        #expect(String(data: packet.dropFirst(14), encoding: .utf8) == text)
        let large = DisplayProtocol.clipboard(String(repeating: "ế", count: 100_000), paste: false)
        #expect(large.count <= 262_144)
        #expect(String(data: large.dropFirst(14), encoding: .utf8) != nil)
        let injected = DisplayProtocol.text(String(repeating: "ế", count: 150))
        #expect(injected.count <= 305)
        #expect(String(data: injected.dropFirst(5), encoding: .utf8) != nil)
    }
    @Test func embeddedBootNeverOpensAnEmulatorWindowAndCanKeepAudio() {
        let args = AVDConfiguration.launchArguments(DeviceProfile(), port: 5580)
        #expect(args.contains("-no-window"))
        #expect(!args.contains("-no-audio"))
        #expect(AVDConfiguration.launchArguments(DeviceProfile(), port: 5580, muteAudio: true).contains("-no-audio"))
    }
}
