import CoreGraphics
import Foundation
import ImageIO
import MandroidCore

extension MandroidEProbe {
    static func validateRegressionCapture(_ file: URL, report: URL) throws {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
            throw MandroidError.message("Cannot decode regression capture")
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
        try JSONSerialization.data(withJSONObject: ["passed": passed, "width": width, "height": height,
                                                    "fixtureGreenPixels": green, "totalPixels": width * height],
                                   options: [.prettyPrinted, .sortedKeys]).write(to: report, options: .atomic)
        guard passed else { throw MandroidError.message("Secure fixture is still black: capture pixel verification failed") }
    }

    @MainActor static func regressionCapture(root: URL, id: UUID, apk: URL) async throws {
        let paths = RuntimePaths(root: root)
        guard try String(contentsOf: root.appendingPathComponent(".regression-root"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) == "disposable",
              let profile = try ProfileStore(paths: paths).load().first(where: { $0.id == id }),
              profile.name.hasPrefix("Regression ") else {
            throw MandroidError.message("Capture regression requires an explicitly marked disposable profile")
        }
        let lock = try RuntimeDataLock(paths: paths)
        defer { withExtendedLifetime(lock) {} }
        let session = EmulatorSession(paths: paths)
        let policy = ScreenCapturePolicy(paths: paths)
        let display = AndroidDisplaySession(paths: paths)
        do {
            try await session.start(profile, headless: true, muteAudio: true)
            if session.magiskAvailable { try await session.verifyMagiskRoot() }
            try await session.installAPK(apk)
            guard let serial = session.serial else { throw MandroidError.message("Missing capture serial") }
            try await display.start(serial: serial, deviceID: profile.id)
            try await policy.start(emulator: session)
            guard policy.isActive else { throw MandroidError.message("Capture policy is inactive") }
            _ = try await CommandRunner.run(paths.adb, ["-s", serial, "shell", "am", "force-stop", "app.mandroide.displayprobe"], environment: paths.environment)
            _ = try await CommandRunner.run(paths.adb, ["-s", serial, "shell", "am", "start", "-W", "-n", "app.mandroide.displayprobe/.MainActivity"], environment: paths.environment)
            try await Task.sleep(for: .seconds(1))
            let file = root.appendingPathComponent("secure-display.png")
            try await session.screenshot(to: file)
            try validateRegressionCapture(file, report: root.appendingPathComponent("capture-pixels.json"))
            await policy.stop(); await display.stop(); await session.stop()
            print("REGRESSION_CAPTURE_PASSED", profile.androidVersion.rawValue, profile.imageFlavor.rawValue)
        } catch {
            await policy.stop(); await display.stop(); await session.stop()
            throw error
        }
    }
}
