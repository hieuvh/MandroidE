import AppKit

let output = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let iconset = output.appendingPathComponent("AppIcon.iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let pixels = size * scale
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
                                      isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        let unit = CGFloat(pixels) / 1024
        let rect = NSRect(x: 50 * unit, y: 50 * unit, width: 924 * unit, height: 924 * unit)
        NSColor(calibratedRed: 0.075, green: 0.10, blue: 0.12, alpha: 1).setFill()
        NSBezierPath(roundedRect: rect, xRadius: 210 * unit, yRadius: 210 * unit).fill()
        // Original geometric M monogram. SF Symbols are for in-app controls,
        // not app icons or logos; no Apple glyph is exported into this asset.
        let monogram = NSBezierPath()
        let points: [(CGFloat, CGFloat)] = [
            (270, 260), (270, 764), (376, 764), (512, 516),
            (648, 764), (754, 764), (754, 260), (638, 260),
            (638, 536), (554, 384), (470, 384), (386, 536), (386, 260)
        ]
        monogram.move(to: NSPoint(x: points[0].0 * unit, y: points[0].1 * unit))
        for point in points.dropFirst() {
            monogram.line(to: NSPoint(x: point.0 * unit, y: point.1 * unit))
        }
        monogram.close()
        NSColor(calibratedRed: 0.38, green: 0.88, blue: 0.69, alpha: 1).setFill()
        monogram.fill()
        NSGraphicsContext.restoreGraphicsState()
        let suffix = scale == 2 ? "@2x" : ""
        try bitmap.representation(using: .png, properties: [:])!
            .write(to: iconset.appendingPathComponent("icon_\(size)x\(size)\(suffix).png"))
    }
}
let process = Process()
process.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
process.arguments = ["-c", "icns", iconset.path, "-o", output.appendingPathComponent("AppIcon.icns").path]
try process.run(); process.waitUntilExit()
guard process.terminationStatus == 0 else { exit(1) }
try FileManager.default.removeItem(at: iconset)
