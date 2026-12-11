import CryptoKit
import Foundation
import Testing
@testable import MandroidCore

@Suite("Offline device backup, restore and cloning")
struct DeviceArchiveTests {
    private struct Fixture {
        let directory: URL
        let paths: RuntimePaths
        let profile: DeviceProfile
        let other: DeviceProfile
        let service: DeviceArchiveService
        let backup: URL
        var avd: URL { paths.avds.appendingPathComponent(profile.avdName + ".avd") }
        init(magisk: Bool = false, hardware: DeviceHardware = DeviceHardware(), gameControls: GameControls = GameControls()) throws {
            directory = FileManager.default.temporaryDirectory.appendingPathComponent("MandroidE-archive-\(UUID())")
            paths = RuntimePaths(root: directory.appendingPathComponent("data"))
            try paths.prepareDirectories()
            profile = DeviceProfile(name: "Source ' device", rootEnabled: !magisk, writableSystem: true,
                                    imageFlavor: magisk ? .googlePlay : .aosp, magiskEnabled: magisk,
                                    hardware: hardware, gameControls: gameControls)
            other = DeviceProfile(name: "Other machine", imageFlavor: profile.imageFlavor)
            service = DeviceArchiveService(paths: paths)
            backup = directory.appendingPathComponent("test.mandroidebackup")
            try ProfileStore(paths: paths).save([profile, other])
            try Self.write("#!/bin/sh\nexit 0\n", to: paths.emulator)
            try Self.write("#!/bin/sh\nprintf 'List of devices attached\\n'\n", to: paths.adb)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: paths.emulator.path)
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: paths.adb.path)
            let image = paths.image(flavor: profile.imageFlavor)
            try Self.write("system", to: image.appendingPathComponent("system.img"))
            try Self.write("stock ramdisk", to: image.appendingPathComponent("ramdisk.img"))
            let archive = SDKArchive(url: URL(string: "https://dl.google.com/android/repository/test.zip")!, size: 100,
                                     checksum: String(repeating: "a", count: 64), checksumType: "sha256")
            let packages = ["emulator", "platform-tools", profile.imageFlavor.packageID()].map {
                SDKPackage(id: $0, name: $0, revision: "9.0.0", archive: archive, licenseID: "test")
            }
            try JSONEncoder().encode(RuntimeReceipt(plan: RuntimePlan(packages: packages, licenses: []), acceptedAt: Date()))
                .write(to: paths.installationReceipt(for: profile.imageFlavor))
            try AVDConfiguration.write(profile, paths: paths)
            try AVDConfiguration.write(other, paths: paths)
            let source = paths.avds.appendingPathComponent(profile.avdName + ".avd")
            try Self.write("apps accounts overlay-data", to: source.appendingPathComponent("userdata-qemu.img"))
            try Self.write("encryption key", to: source.appendingPathComponent("encryptionkey.img"))
            try Self.write("SD card", to: source.appendingPathComponent("sdcard.img"))
            try Self.write("adb key", to: source.appendingPathComponent("data/misc/adb/key"))
            try Self.write("modem", to: source.appendingPathComponent("modem_simulator/modem_nvram.json"))
            try Self.write("volatile cache", to: source.appendingPathComponent("cache.img"))
            try Self.write("stale path", to: source.appendingPathComponent("hardware-qemu.ini"))
            try Self.write("lock", to: source.appendingPathComponent("multiinstance.lock"))
            try Self.write("snapshot", to: source.appendingPathComponent("snapshots/test/file"))
            try Self.write("OTHER", to: paths.avds.appendingPathComponent(other.avdName + ".avd/userdata-qemu.img"))
            if magisk {
                let patch = MagiskInstallation.ramdisk(paths: paths, profile: profile)
                try Self.write("patched ramdisk", to: patch)
                let receipt = MagiskReceipt(deviceID: profile.id, version: MagiskInstallation.version,
                                            architecture: HostArchitecture.current.androidABI,
                                            sourceSHA256: MagiskInstallation.digest(image.appendingPathComponent("ramdisk.img")),
                                            patchedSHA256: MagiskInstallation.digest(patch), installedAt: Date())
                try JSONEncoder().encode(receipt).write(to: MagiskInstallation.receipt(paths: paths, profile: profile))
            }
        }
        static func write(_ string: String, to file: URL) throws {
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data(string.utf8).write(to: file)
        }
        func cleanUp() { try? FileManager.default.removeItem(at: directory) }
        func assertOtherIntact() throws {
            #expect(try String(contentsOf: paths.avds.appendingPathComponent(other.avdName + ".avd/userdata-qemu.img"), encoding: .utf8) == "OTHER")
            #expect(try String(contentsOf: paths.image(flavor: profile.imageFlavor).appendingPathComponent("system.img"), encoding: .utf8) == "system")
        }
        func modifyManifest(_ update: (inout [String: Any]) -> Void) throws {
            let file = backup.appendingPathComponent("manifest.json")
            var object = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
            update(&object)
            try JSONSerialization.data(withJSONObject: object).write(to: file)
        }
    }

    @Test(arguments: [false, true])
    func backupAndRestorePreserveDataKeysAndRemapMagisk(magisk: Bool) async throws {
        let f = try Fixture(magisk: magisk); defer { f.cleanUp() }
        let manifest = try await f.service.backup(id: f.profile.id, to: f.backup)
        #expect(manifest.files.contains { $0.path == "avd/encryptionkey.img" })
        #expect(!manifest.files.contains { $0.path.contains("cache") || $0.path.contains("snapshot") || $0.path.contains("lock") || $0.path.contains("config.ini") })
        #expect(try DeviceArchiveService.inspect(f.backup).profile == f.profile)
        let created = try await f.service.restore(from: f.backup, name: "Restored")
        #expect(created.id != f.profile.id); #expect(created.writableSystem)
        let target = f.paths.avds.appendingPathComponent(created.avdName + ".avd")
        for file in ["userdata-qemu.img", "encryptionkey.img", "sdcard.img", "data/misc/adb/key", "modem_simulator/modem_nvram.json"] {
            #expect(try Data(contentsOf: target.appendingPathComponent(file)) == Data(contentsOf: f.avd.appendingPathComponent(file)))
        }
        let descriptor = try String(contentsOf: f.paths.avds.appendingPathComponent(created.avdName + ".ini"), encoding: .utf8)
        #expect(descriptor.contains(target.path)); #expect(!descriptor.contains(".staging"))
        let config = try String(contentsOf: target.appendingPathComponent("config.ini"), encoding: .utf8)
        #expect(config.contains("AvdId=\(created.avdName)")); #expect(config.contains(f.paths.image(flavor: created.imageFlavor).path))
        if magisk { #expect(try MagiskInstallation.validate(paths: f.paths, profile: created).deviceID == created.id) }
        #expect(try ProfileStore(paths: f.paths).load().count == 3)
        try f.assertOtherIntact()
    }

    @Test func clonedMachineStaysIndependentAfterOriginalIsDeleted() async throws {
        let f = try Fixture(magisk: true); defer { f.cleanUp() }
        let cloned = try await f.service.clone(id: f.profile.id, name: "Clone")
        let data = f.paths.avds.appendingPathComponent(cloned.avdName + ".avd/userdata-qemu.img")
        try Fixture.write("CLONE ONLY", to: data)
        #expect(try String(contentsOf: f.avd.appendingPathComponent("userdata-qemu.img"), encoding: .utf8) == "apps accounts overlay-data")
        _ = try DeviceRemoval(paths: f.paths).remove(id: f.profile.id)
        #expect(try String(contentsOf: data, encoding: .utf8) == "CLONE ONLY")
        #expect(try MagiskInstallation.validate(paths: f.paths, profile: cloned).deviceID == cloned.id)
        try f.assertOtherIntact()
    }

    @Test func latestVersionPreservesHardwareAndControlsAcrossBackupRestoreAndClone() async throws {
        var controls = GameControls()
        controls.enabled = true; controls.trackpadEnabled = true
        controls.joystick = NormalizedTouchPoint(x: 0.22, y: 0.74)
        controls.actions[0].position = NormalizedTouchPoint(x: 0.8, y: 0.6)
        controls.fps = FPSControls(camera: .init(x: 0.7, y: 0.5), sensitivity: 2.3, invertY: true)
        let hardware = DeviceHardware(width: 1280, height: 720, density: 240, dataDiskGB: 16)
        let f = try Fixture(hardware: hardware, gameControls: controls); defer { f.cleanUp() }
        let manifest = try await f.service.backup(id: f.profile.id, to: f.backup)
        #expect(manifest.formatVersion == 3)
        let restored = try await f.service.restore(from: f.backup, name: "Gaming restored")
        let clone = try await f.service.clone(id: f.profile.id, name: "Gaming clone")
        for device in [restored, clone] {
            #expect(device.hardware == hardware); #expect(device.gameControls == controls)
            let config = try String(contentsOf: f.paths.avds.appendingPathComponent(device.avdName + ".avd/config.ini"), encoding: .utf8)
            #expect(config.contains("hw.lcd.width=1280")); #expect(config.contains("disk.dataPartition.size=16G"))
        }
        // Replacing a whole device may change disk size; editing an existing disk may not.
        let replaced = try await f.service.restore(from: f.backup, name: f.other.name, replacingID: f.other.id)
        #expect(replaced.id == f.other.id); #expect(replaced.hardware == hardware)
        #expect(try String(contentsOf: f.paths.avds.appendingPathComponent(replaced.avdName + ".avd/userdata-qemu.img"), encoding: .utf8) == "apps accounts overlay-data")
    }

    @Test func legacyVersionOneBackupRestoresWithOriginalHardwareAndControlsDefaults() async throws {
        let f = try Fixture(); defer { f.cleanUp() }
        _ = try await f.service.backup(id: f.profile.id, to: f.backup)
        try f.modifyManifest { object in
            object["formatVersion"] = 1
            var profile = object["profile"] as! [String: Any]
            profile.removeValue(forKey: "hardware"); profile.removeValue(forKey: "gameControls")
            object["profile"] = profile
        }
        let restored = try await f.service.restore(from: f.backup, name: "Legacy")
        #expect(restored.hardware == DeviceHardware()); #expect(restored.gameControls == GameControls())
        try f.assertOtherIntact()
    }

    @Test func legacyVersionTwoKeepsExistingGameLayoutAndDefaultsFPS() async throws {
        let controls = GameControls(enabled: true, joystick: .init(x: 0.2, y: 0.7))
        let f = try Fixture(hardware: DevicePreset.gaming.hardware!, gameControls: controls); defer { f.cleanUp() }
        _ = try await f.service.backup(id: f.profile.id, to: f.backup)
        try f.modifyManifest { object in
            object["formatVersion"] = 2
            var profile = object["profile"] as! [String: Any]
            var game = profile["gameControls"] as! [String: Any]; game.removeValue(forKey: "fps")
            profile["gameControls"] = game; object["profile"] = profile
        }
        let restored = try await f.service.restore(from: f.backup, name: "0.9 restored")
        #expect(restored.hardware == f.profile.hardware); #expect(restored.gameControls == controls)
        try f.assertOtherIntact()
    }

    @Test func replacingRestoresSelectedIdentityAndKeepsBackupAndOtherDevices() async throws {
        let f = try Fixture(); defer { f.cleanUp() }
        _ = try await f.service.backup(id: f.profile.id, to: f.backup)
        try Fixture.write("CHANGED", to: f.avd.appendingPathComponent("userdata-qemu.img"))
        let restored = try await f.service.restore(from: f.backup, name: f.profile.name, replacingID: f.profile.id)
        #expect(restored.id == f.profile.id)
        #expect(try ProfileStore(paths: f.paths).load().count == 2)
        #expect(try String(contentsOf: f.avd.appendingPathComponent("userdata-qemu.img"), encoding: .utf8) == "apps accounts overlay-data")
        _ = try DeviceArchiveService.inspect(f.backup)
        try f.assertOtherIntact()
    }

    @Test func corruptPayloadCannotReplaceCurrentMachine() async throws {
        let f = try Fixture(); defer { f.cleanUp() }
        _ = try await f.service.backup(id: f.profile.id, to: f.backup)
        let exported = f.backup.appendingPathComponent("avd/userdata-qemu.img")
        let size = try Data(contentsOf: exported).count
        try Data(repeating: 0x78, count: size).write(to: exported)
        await #expect(throws: (any Error).self) { try await f.service.restore(from: f.backup, name: "Bad", replacingID: f.profile.id) }
        #expect(try String(contentsOf: f.avd.appendingPathComponent("userdata-qemu.img"), encoding: .utf8) == "apps accounts overlay-data")
        #expect(try ProfileStore(paths: f.paths).load() == [f.profile, f.other])
        try f.assertOtherIntact()
    }

    @Test(arguments: ["traversal", "duplicate", "version", "symlink", "runtime"])
    func rejectsInvalidBackupBeforePublishingAnything(kind: String) async throws {
        let f = try Fixture(); defer { f.cleanUp() }
        _ = try await f.service.backup(id: f.profile.id, to: f.backup)
        if kind == "symlink" {
            let exported = f.backup.appendingPathComponent("avd/userdata-qemu.img")
            try FileManager.default.removeItem(at: exported)
            try FileManager.default.createSymbolicLink(at: exported, withDestinationURL: f.avd.appendingPathComponent("userdata-qemu.img"))
        } else {
            try f.modifyManifest { object in
                if kind == "version" { object["formatVersion"] = 999; return }
                if kind == "runtime" {
                    var image = object["systemImage"] as! [String: Any]; image["revision"] = "different"; object["systemImage"] = image; return
                }
                var files = object["files"] as! [[String: Any]]
                if kind == "duplicate" { files.append(files[0]) }
                else { files[0]["path"] = "avd/../../outside" }
                object["files"] = files
            }
        }
        await #expect(throws: (any Error).self) { try await f.service.restore(from: f.backup, name: "Bad") }
        #expect(try ProfileStore(paths: f.paths).load() == [f.profile, f.other])
        try f.assertOtherIntact()
    }

    @Test func refusesRunningDevicesAndExistingBackupDestinations() async throws {
        let f = try Fixture(); defer { f.cleanUp() }
        await #expect(throws: (any Error).self) { try await f.service.backup(id: f.profile.id, to: f.backup, activeDeviceID: f.other.id) }
        await #expect(throws: (any Error).self) { try await f.service.clone(id: f.profile.id, name: "Clone", activeDeviceID: f.profile.id) }
        _ = try await f.service.backup(id: f.profile.id, to: f.backup)
        let manifest = try Data(contentsOf: f.backup.appendingPathComponent("manifest.json"))
        await #expect(throws: (any Error).self) { try await f.service.backup(id: f.profile.id, to: f.backup) }
        #expect(try Data(contentsOf: f.backup.appendingPathComponent("manifest.json")) == manifest)
    }

    @Test func rejectsAnEmulatorThatOutlivedItsAppSession() async throws {
        let f = try Fixture(); defer { f.cleanUp() }
        _ = try await f.service.backup(id: f.profile.id, to: f.backup)
        let script = "#!/bin/sh\nif [ \"$1\" = devices ]; then printf 'List of devices attached\\nemulator-5580\\tdevice\\n'; else printf '\(f.profile.avdName)\\nOK\\n'; fi\n"
        try Fixture.write(script, to: f.paths.adb)
        await #expect(throws: (any Error).self) { try await f.service.clone(id: f.profile.id, name: "Bad") }
        await #expect(throws: (any Error).self) { try await f.service.restore(from: f.backup, name: "Bad", replacingID: f.profile.id) }
        #expect(try ProfileStore(paths: f.paths).load() == [f.profile, f.other])
    }

    @Test(arguments: [false, true])
    func cancellationNeverPublishesPartialBackupOrNewProfile(backup: Bool) async throws {
        let f = try Fixture(); defer { f.cleanUp() }
        let task = Task {
            let cancel: DeviceArchiveService.Progress = { _ in withUnsafeCurrentTask { $0?.cancel() } }
            if backup { _ = try await f.service.backup(id: f.profile.id, to: f.backup, onProgress: cancel) }
            else { _ = try await f.service.clone(id: f.profile.id, name: "Cancelled", onProgress: cancel) }
        }
        await #expect(throws: CancellationError.self) { try await task.value }
        #expect(try ProfileStore(paths: f.paths).load() == [f.profile, f.other])
        #expect(!FileTransaction.exists(f.backup))
    }

    @Test func rejectsBackingFilesOutsideTheSourceMachine() async throws {
        let f = try Fixture(); defer { f.cleanUp() }
        let backing = f.paths.avds.appendingPathComponent(f.other.avdName + ".avd/userdata-qemu.img").path
        var header = Data(repeating: 0, count: 104)
        header.replaceSubrange(0..<4, with: [0x51, 0x46, 0x49, 0xfb])
        func put(_ value: UInt64, at offset: Int, count: Int) {
            for index in 0..<count { header[offset + index] = UInt8(truncatingIfNeeded: value >> ((count - index - 1) * 8)) }
        }
        put(3, at: 4, count: 4); put(104, at: 8, count: 8)
        put(UInt64(backing.utf8.count), at: 16, count: 4); put(1_048_576, at: 24, count: 8)
        header.append(Data(backing.utf8))
        try header.write(to: f.avd.appendingPathComponent("userdata-qemu.img.qcow2"))
        await #expect(throws: (any Error).self) { try await f.service.backup(id: f.profile.id, to: f.backup) }
        #expect(!FileTransaction.exists(f.backup)); try f.assertOtherIntact()
    }

    @Test(.enabled(if: ProcessInfo.processInfo.environment["MANDROIDE_TEST_QEMU_IMG"] != nil))
    func flattensRealQCOWOverlayAndRestoresWithoutItsOriginalBacking() async throws {
        let f = try Fixture(); defer { f.cleanUp() }
        let tool = URL(fileURLWithPath: try #require(ProcessInfo.processInfo.environment["MANDROIDE_TEST_QEMU_IMG"]))
        try FileManager.default.createSymbolicLink(at: f.paths.sdk.appendingPathComponent("emulator/qemu-img"), withDestinationURL: tool)
        var base = Data(repeating: 0, count: 1_048_576)
        base.replaceSubrange(0..<4, with: Data("BASE".utf8))
        let backing = f.avd.appendingPathComponent("userdata-qemu.img")
        try base.write(to: backing)
        var merged = base; merged.replaceSubrange(65_536..<65_543, with: Data("OVERLAY".utf8))
        let updated = f.directory.appendingPathComponent("updated.raw")
        try merged.write(to: updated)
        let overlay = f.avd.appendingPathComponent("userdata-qemu.img.qcow2")
        _ = try await CommandRunner.run(tool, ["convert", "-f", "raw", "-O", "qcow2", "-o", "backing_file=\(backing.path),backing_fmt=raw", updated.path, overlay.path])
        _ = try await f.service.backup(id: f.profile.id, to: f.backup)
        #expect(try Data(contentsOf: f.backup.appendingPathComponent("avd/userdata-qemu.img")) == merged)
        _ = try DeviceRemoval(paths: f.paths).remove(id: f.profile.id)
        let restored = try await f.service.restore(from: f.backup, name: "No original backing")
        #expect(try Data(contentsOf: f.paths.avds.appendingPathComponent(restored.avdName + ".avd/userdata-qemu.img")) == merged)
        try f.assertOtherIntact()
    }
}
