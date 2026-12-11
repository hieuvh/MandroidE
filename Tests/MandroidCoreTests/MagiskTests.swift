import Foundation
import Testing
@testable import MandroidCore

@Suite("Magisk boot images and per-device isolation")
struct MagiskTests {
    private func entry(_ name: String, content: String = "", mode: UInt32 = 0o100750) -> Data {
        let nameData = Data((name + "\0").utf8), body = Data(content.utf8)
        let fields: [UInt32] = [1, mode, 0, 0, 1, 0, UInt32(body.count), 0, 0, 0, 0, UInt32(nameData.count), 0]
        var data = Data(("070701" + fields.map { String(format: "%08x", $0) }.joined()).utf8)
        data.append(nameData)
        data.append(Data(repeating: 0, count: (4 - data.count % 4) % 4))
        data.append(body)
        data.append(Data(repeating: 0, count: (4 - data.count % 4) % 4))
        return data
    }
    private var trailer: Data { entry("TRAILER!!!", mode: 0) }

    @Test func mergesConcatenatedArchivesAndPreservesLaterEntries() throws {
        let first = entry("init", content: "old-init") + trailer + Data(repeating: 0, count: 16)
        let second = entry("init", content: "new-init") + entry("lib/modules/kernel.ko", content: "kernel-module") + trailer
        let merged = try MagiskBootImage.mergeCPIO(first + second)
        let text = String(decoding: merged, as: UTF8.self)
        #expect(!text.contains("old-init"))
        #expect(text.contains("new-init"))
        #expect(text.contains("kernel-module"))
        #expect(text.components(separatedBy: "TRAILER!!!").count == 2)
        let boot = try MagiskBootImage.make(from: first + second)
        #expect(boot.prefix(8) == Data("ANDROID!".utf8))
        #expect(boot.count % 2048 == 0)
        let ramdiskSize = (0..<4).reduce(UInt32(0)) { $0 | UInt32(boot[16 + $1]) << ($1 * 8) }
        #expect(Int(ramdiskSize) == merged.count)
        #expect(boot.subdata(in: 2048..<(2048 + merged.count)) == merged)
    }
    @Test func rejectsTruncatedUnsafeOrUnsupportedRamdisks() {
        #expect(throws: (any Error).self) { try MagiskBootImage.make(from: Data("garbage".utf8)) }
        #expect(throws: (any Error).self) { try MagiskBootImage.mergeCPIO(entry("../escape") + trailer) }
        #expect(throws: (any Error).self) { try MagiskBootImage.mergeCPIO(entry("/init") + trailer) }
        #expect(throws: (any Error).self) { try MagiskBootImage.mergeCPIO(entry("lib/modules/kernel.ko") + trailer) }
        #expect(throws: (any Error).self) { try MagiskBootImage.mergeCPIO(Data(entry("init").dropLast(4))) }
        #expect(throws: (any Error).self) { try MagiskBootImage.decompress(Data([2, 33, 76, 24, 255, 255, 255, 255])) }
    }
    @Test func selectsOnlyTheRequestedDeviceRamdiskAndKeepsStockModeAvailable() throws {
        let paths = RuntimePaths(root: URL(fileURLWithPath: "/tmp/Mandroid test 'space'"))
        let stock = DeviceProfile()
        var rooted = stock; rooted.magiskEnabled = true
        #expect(try rooted.validated() == rooted)
        let privateRamdisk = MagiskInstallation.ramdisk(paths: paths, profile: rooted)
        let stockArguments = AVDConfiguration.launchArguments(stock, port: 5580, magiskRamdisk: privateRamdisk)
        let rootArguments = AVDConfiguration.launchArguments(rooted, port: 5580, magiskRamdisk: privateRamdisk)
        #expect(!stockArguments.contains("-ramdisk"))
        #expect(rootArguments.suffix(2) == ["-ramdisk", privateRamdisk.path])
        #expect(MagiskInstallation.ramdisk(paths: paths, profile: DeviceProfile()) != privateRamdisk)
        #expect(throws: (any Error).self) { try DeviceProfile(imageFlavor: .aosp, magiskEnabled: true).validated() }
    }
    @Test func receiptDetectsStockUpdatesTamperingAndAnotherDevice() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = RuntimePaths(root: root)
        let profile = DeviceProfile(magiskEnabled: true)
        let stock = paths.image(flavor: .googlePlay).appendingPathComponent("ramdisk.img")
        let patched = MagiskInstallation.ramdisk(paths: paths, profile: profile)
        for directory in [stock.deletingLastPathComponent(), patched.deletingLastPathComponent()] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try Data("stock".utf8).write(to: stock)
        try Data("patched".utf8).write(to: patched)
        let receipt = MagiskReceipt(deviceID: profile.id, version: MagiskInstallation.version,
                                     architecture: HostArchitecture.current.androidABI,
                                     sourceSHA256: MagiskInstallation.digest(stock), patchedSHA256: MagiskInstallation.digest(patched),
                                     installedAt: Date())
        try JSONEncoder().encode(receipt).write(to: MagiskInstallation.receipt(paths: paths, profile: profile))
        #expect(MagiskInstallation.isInstalled(paths: paths, profile: profile))
        #expect(!MagiskInstallation.isInstalled(paths: paths, profile: DeviceProfile(magiskEnabled: true)))
        try Data("tampered".utf8).write(to: patched)
        #expect(!MagiskInstallation.isInstalled(paths: paths, profile: profile))
        try Data("patched".utf8).write(to: patched)
        try Data("updated stock".utf8).write(to: stock)
        #expect(!MagiskInstallation.isInstalled(paths: paths, profile: profile))
    }
}
