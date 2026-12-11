import CoreGraphics
import Foundation
import ImageIO

// Inspect a fixture PNG; this never edits the image or captures the Mac display.
guard CommandLine.arguments.count == 2 else {
    fputs("Usage: swift scripts/check-regression-capture.swift <fixture.png>\n", stderr)
    exit(2)
}
let url = URL(fileURLWithPath: CommandLine.arguments[1])
guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
    fputs("Cannot decode fixture PNG.\n", stderr)
    exit(1)
}
let width = image.width, height = image.height
var bytes = [UInt8](repeating: 0, count: width * height * 4)
let green = bytes.withUnsafeMutableBytes { buffer -> Int in
    let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                            bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let pixels = buffer.bindMemory(to: UInt8.self)
    return stride(from: 0, to: pixels.count, by: 4).reduce(0) { count, offset in
        count + (abs(Int(pixels[offset]) - 47) <= 3 && abs(Int(pixels[offset + 1]) - 191) <= 3 && abs(Int(pixels[offset + 2]) - 150) <= 3 ? 1 : 0)
    }
}
let passed = green > width * height / 10
let data = try JSONSerialization.data(withJSONObject: ["width": width, "height": height, "fixtureGreenPixels": green,
                                                      "totalPixels": width * height, "passed": passed], options: [.prettyPrinted, .sortedKeys])
print(String(decoding: data, as: UTF8.self))
exit(passed ? 0 : 1)
