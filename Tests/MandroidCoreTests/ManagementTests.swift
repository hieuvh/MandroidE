import CryptoKit
import Foundation
import Testing
@testable import MandroidCore

@Suite("Android versions, automatic root and device removal")
struct ManagementTests {
    private func temporaryRoot() throws -> RuntimePaths {
        let paths = RuntimePaths(root: FileManager.default.temporaryDirectory.appendingPathComponent("MandroidE-management-\(UUID().uuidString)"))
        try paths.prepareDirectories(); return paths
    }
    @Test func android12UsesItsOwnImageReceiptAndRootRelease() throws {
        let paths = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let tools = try Data(contentsOf: #require(Bundle.module.url(forResource: "repository", withExtension: "xml", subdirectory: "Fixtures")))
        let images = try Data(contentsOf: #require(Bundle.module.url(forResource: "play-images-31", withExtension: "xml", subdirectory: "Fixtures")))
        let plan = try SDKRepository.plan(tools: tools, images: images, architecture: .arm64, version: .android12)
        #expect(try plan.androidVersion(architecture: .arm64) == .android12)
        #expect(try plan.imageFlavor(architecture: .arm64) == .googlePlay)
        #expect(plan.packages[2].archive.url.lastPathComponent == "arm64-v8a-31_r09-darwin.zip")
        #expect(plan.packages[2].archive.size == 1_468_377_491)
        #expect(throws: (any Error).self) { try plan.androidVersion(architecture: .intel) }
        let profile = DeviceProfile(name: "Android 12", androidVersion: .android12, automaticRoot: true)
        try AVDConfiguration.write(profile, paths: paths, architecture: .arm64)
        let config = try String(contentsOf: paths.avds.appendingPathComponent(profile.avdName + ".avd/config.ini"), encoding: .utf8)
        #expect(config.contains("target=android-31")); #expect(!config.contains("android-35"))
        #expect(config.contains("hw.audioInput=no")); #expect(config.contains("hw.audioOutput=yes"))
        let arguments = AVDConfiguration.launchArguments(profile, port: 5580)
        #expect(arguments.contains("-Vulkan"))
        #expect(!arguments.contains("-no-audio"))
        #expect(!AVDConfiguration.launchArguments(DeviceProfile(), port: 5580).contains("-Vulkan"))
        #expect(paths.image(flavor: .googlePlay, version: .android12) != paths.image(flavor: .googlePlay))
        #expect(paths.installationReceipt(for: .googlePlay, version: .android12) != paths.installationReceipt(for: .googlePlay))
        #expect(MagiskRelease.compatible(with: .android12).versionCode == "26400")
        #expect(MagiskRelease.compatible(with: .android14).version == "26.4")
        #expect(MagiskRelease.compatible(with: .android15).versionCode == "30600")
    }
    @Test func oldProfilesKeepAPI35AndAutomaticRootIsOptIn() throws {
        let profile = DeviceProfile(name: "Android 12 Google Play")
        var object = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(profile)) as? [String: Any])
        object.removeValue(forKey: "androidVersion"); object.removeValue(forKey: "automaticRoot")
        let old = try JSONDecoder().decode(DeviceProfile.self, from: JSONSerialization.data(withJSONObject: object))
        #expect(old.androidVersion == .android15)
        #expect(!old.automaticRoot)
        #expect(old.id == profile.id)
    }
    @Test func onlyExactPreviouslyAcceptedLicenseTextCanBeReused() throws {
        let paths = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let license = SDKLicense(id: "android-sdk-license", text: "accepted terms")
        let plan = RuntimePlan(packages: [], licenses: [license])
        let installer = RuntimeInstaller(paths: paths)
        #expect(!installer.licensesAccepted(for: plan))
        let directory = paths.sdk.appendingPathComponent("licenses")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let hash = Insecure.SHA1.hash(data: Data(license.text.utf8)).map { String(format: "%02x", $0) }.joined()
        try (hash + "\n").write(to: directory.appendingPathComponent(license.id), atomically: true, encoding: .utf8)
        #expect(installer.licensesAccepted(for: plan))
        #expect(!installer.licensesAccepted(for: RuntimePlan(packages: [], licenses: [SDKLicense(id: license.id, text: "new legal terms") ])))
        #expect(!installer.licensesAccepted(for: RuntimePlan(packages: [], licenses: [SDKLicense(id: "../escape", text: license.text)])))
    }
    @Test func removalDeletesOnlyChosenDeviceDataAndLeavesSharedRuntime() throws {
        let paths = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let chosen = DeviceProfile(name: "Disposable QA device"), keep = DeviceProfile(name: "Keep", androidVersion: .android12)
        try ProfileStore(paths: paths).save([chosen, keep])
        for profile in [chosen, keep] {
            try AVDConfiguration.write(profile, paths: paths)
            let patch = MagiskInstallation.directory(paths: paths, profile: profile)
            try FileManager.default.createDirectory(at: patch, withIntermediateDirectories: true)
            try Data("private patch".utf8).write(to: patch.appendingPathComponent("ramdisk.img"))
            try Data("log".utf8).write(to: paths.logs.appendingPathComponent(profile.avdName + "-display-test.log"))
        }
        let shared = paths.sdk.appendingPathComponent("shared-sentinel")
        try Data("shared".utf8).write(to: shared)
        #expect(throws: (any Error).self) { try DeviceRemoval(paths: paths).remove(id: chosen.id, activeDeviceID: chosen.id) }
        let remaining = try DeviceRemoval(paths: paths).remove(id: chosen.id)
        #expect(remaining == [keep])
        #expect(!FileManager.default.fileExists(atPath: paths.avds.appendingPathComponent(chosen.avdName + ".avd").path))
        #expect(!FileManager.default.fileExists(atPath: MagiskInstallation.directory(paths: paths, profile: chosen).path))
        #expect(!FileManager.default.fileExists(atPath: paths.logs.appendingPathComponent(chosen.avdName + "-display-test.log").path))
        #expect(FileManager.default.fileExists(atPath: paths.avds.appendingPathComponent(keep.avdName + ".avd/config.ini").path))
        #expect(try Data(contentsOf: shared) == Data("shared".utf8))
        _ = try DeviceRemoval(paths: paths).remove(id: keep.id)
        #expect(try ProfileStore(paths: paths).load().isEmpty)
    }
    @Test func removalRefusesSymlinkedParentOutsideAppData() throws {
        let paths = try temporaryRoot(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let outside = FileManager.default.temporaryDirectory.appendingPathComponent("MandroidE-outside-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: outside) }
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        try FileManager.default.removeItem(at: paths.avds)
        try FileManager.default.createSymbolicLink(at: paths.avds, withDestinationURL: outside)
        let profile = DeviceProfile()
        try ProfileStore(paths: paths).save([profile])
        #expect(throws: (any Error).self) { try DeviceRemoval(paths: paths).remove(id: profile.id) }
        #expect(try ProfileStore(paths: paths).load() == [profile])
        #expect(FileManager.default.fileExists(atPath: outside.path))
    }
}

@Suite("Frida download validation and native decompression")
struct FridaTests {
    @Test func identifiesPIDLifetimeWithoutRepeatedRootRequests() {
        let prefix = "4321 (frida worker (io)) S " + String(repeating: "0 ", count: 18)
        #expect(FridaSession.processStartTicks(prefix + "789123 0 0", pid: 4321) == "789123")
        #expect(FridaSession.processStartTicks(prefix + "789124 0 0", pid: 4321) != "789123")
        #expect(FridaSession.processStartTicks(prefix + "789123 0 0", pid: 999) == nil)
        #expect(FridaSession.processStartTicks("4321 (server) Z " + String(repeating: "0 ", count: 18) + "789123", pid: 4321) == nil)
        #expect(FridaSession.processStartTicks("4321 (server) S 1", pid: 4321) == nil)
    }
    @Test func requiresExactVersionABIAndOfficialURL() throws {
        let good = #"{"tag_name":"17.31.1","assets":[{"name":"frida-server-17.31.1-android-arm64.xz","size":24718712,"browser_download_url":"https://github.com/frida/frida/releases/download/17.31.1/frida-server-17.31.1-android-arm64.xz","digest":"sha256:5ea825e7c352bb883a95acf9a18884655864f10db9428ccf42cc5035b09d04da"}]}"#
        let artifact = try FridaArtifact.parse(Data(good.utf8), requestedVersion: "17.31.1", architecture: .arm64)
        #expect(artifact.sha256?.count == 64)
        #expect(throws: (any Error).self) { try FridaArtifact.parse(Data(good.utf8), requestedVersion: "16.7.19", architecture: .arm64) }
        #expect(throws: (any Error).self) { try FridaArtifact.parse(Data(good.utf8), requestedVersion: nil, architecture: .intel) }
        #expect(throws: (any Error).self) { try FridaArtifact.parse(Data(good.replacingOccurrences(of: "https://github.com/", with: "https://example.com/").utf8), requestedVersion: nil, architecture: .arm64) }
        #expect(!FridaArtifact.validVersion("17.0.0;id")); #expect(!FridaArtifact.validVersion("../17"))
        #expect(FridaArtifact.validVersion("16.7.19"))
    }
    @Test func rejectsWrongELFArchitectureBeforeExecution() throws {
        var elf = Data(repeating: 0, count: 64)
        elf.replaceSubrange(0..<6, with: [0x7f, 0x45, 0x4c, 0x46, 2, 1]); elf[18] = 183
        try FridaArtifact.validateELF(elf, architecture: .arm64)
        #expect(throws: (any Error).self) { try FridaArtifact.validateELF(elf, architecture: .intel) }
        #expect(throws: (any Error).self) { try FridaArtifact.validateELF(Data("#!/bin/sh".utf8), architecture: .arm64) }
    }
    @Test func decompressesXZAndGzipWithSizeAndIntegrityLimits() throws {
        let xz = try Data(contentsOf: #require(Bundle.module.url(forResource: "compression-test", withExtension: "xz", subdirectory: "Fixtures")))
        let gzip = try Data(contentsOf: #require(Bundle.module.url(forResource: "compression-test", withExtension: "gz", subdirectory: "Fixtures")))
        let expected = Data(String(repeating: "Xin chào Android!\n", count: 100).utf8)
        #expect(try CompressedData.decompress(xz, format: .xz) == expected)
        #expect(try CompressedData.decompress(gzip, format: .gzip) == expected)
        #expect(throws: (any Error).self) { try CompressedData.decompress(xz, format: .xz, limit: 100) }
        #expect(throws: (any Error).self) { try CompressedData.decompress(Data(xz.dropLast(20)), format: .xz) }
        #expect(throws: (any Error).self) { try CompressedData.decompress(gzip, format: .xz) }
    }
}
