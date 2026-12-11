import Foundation
import Testing
@testable import MandroidCore

private func temporaryDirectory() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("MandroidE tests '\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

@Suite("Repository selection and download integrity")
struct RepositoryTests {
    func fixture(_ name: String) throws -> Data {
        try Data(contentsOf: #require(Bundle.module.url(forResource: name, withExtension: "xml", subdirectory: "Fixtures")))
    }
    @Test func resolvesStableNativeArchives() throws {
        let tools = try fixture("repository"), images = try fixture("images")
        let plan = try SDKRepository.plan(tools: tools, images: images, architecture: .arm64, flavor: .aosp)
        #expect(plan.packages.count == 3)
        #expect(plan.packages[0].revision == "37.3.10")
        #expect(plan.packages[0].archive.url.lastPathComponent == "emulator-darwin_aarch64-16970787.zip")
        #expect(plan.packages[1].revision == "37.0.3")
        #expect(plan.packages[2].archive.url.absoluteString == "https://dl.google.com/android/repository/sys-img/android/arm64-v8a-35_r02.zip")
        #expect(plan.licenses.map(\.id) == ["android-sdk-license"])
        #expect(plan.downloadSize == 1_206_327_131)
    }
    @Test func refusesWrongArchitectureAndExternalDownloads() throws {
        let tools = try fixture("repository"), images = try fixture("images")
        #expect(throws: (any Error).self) {
            try SDKRepository.plan(tools: tools, images: images, architecture: .intel, flavor: .aosp)
        }
        let changed = Data(String(decoding: tools, as: UTF8.self)
            .replacingOccurrences(of: "emulator-darwin_aarch64-16970787.zip", with: "https://example.com/emulator.zip").utf8)
        #expect(throws: (any Error).self) {
            try SDKRepository.plan(tools: changed, images: images, architecture: .arm64, flavor: .aosp)
        }
    }
    @Test func resolvesOfficialPlayStoreImageAndItsAdditionalLicense() throws {
        let tools = try fixture("repository"), images = try fixture("play-images")
        let plan = try SDKRepository.plan(tools: tools, images: images, architecture: .arm64)
        #expect(try plan.imageFlavor(architecture: .arm64) == .googlePlay)
        #expect(plan.packages[2].id == "system-images;android-35;google_apis_playstore;arm64-v8a")
        #expect(plan.packages[2].archive.url.absoluteString == "https://dl.google.com/android/repository/sys-img/google_apis_playstore/arm64-v8a-35_r09.zip")
        #expect(plan.packages[2].revision == "9.0.0")
        #expect(plan.downloadSize == 2_226_438_876)
        #expect(plan.licenses.map(\.id) == ["android-sdk-arm-dbt-license", "android-sdk-license"])
        #expect(plan.licenses.allSatisfy { !$0.text.isEmpty })
        let intel = try SDKRepository.plan(tools: tools, images: images, architecture: .intel)
        #expect(intel.packages[0].archive.url.lastPathComponent.contains("darwin_x64"))
        #expect(intel.packages[2].id.hasSuffix("x86_64"))
        #expect(throws: (any Error).self) { try intel.imageFlavor(architecture: .arm64) }
    }
    @Test func checksumAndLengthMustBothMatch() throws {
        let directory = try temporaryDirectory(); defer { try? FileManager.default.removeItem(at: directory) }
        let file = directory.appendingPathComponent("payload")
        try Data("hello".utf8).write(to: file)
        let archive = SDKArchive(url: URL(string: "https://dl.google.com/test.zip")!, size: 5,
                                 checksum: "aaf4c61ddcc5e8a2dabede0f3b482cd9aea9434d", checksumType: "sha1")
        try RuntimeInstaller.verify(file, archive: archive)
        try Data("jello".utf8).write(to: file)
        #expect(throws: (any Error).self) { try RuntimeInstaller.verify(file, archive: archive) }
        try Data("hello!".utf8).write(to: file)
        #expect(throws: (any Error).self) { try RuntimeInstaller.verify(file, archive: archive) }
    }
}

@Suite("Device configuration")
struct ConfigurationTests {
    @Test func persistsDevicesAndUsesPrivateAVDDirectory() throws {
        let root = try temporaryDirectory(); defer { try? FileManager.default.removeItem(at: root) }
        let paths = RuntimePaths(root: root)
        let first = DeviceProfile(name: "Máy kiểm thử", memoryMB: 4096, cpuCount: 4, rootEnabled: true, imageFlavor: .aosp)
        let second = DeviceProfile(name: "APK Sandbox")
        let store = ProfileStore(paths: paths)
        try store.save([first, second])
        #expect(try store.load() == [first, second])
        try AVDConfiguration.write(first, paths: paths, architecture: .arm64)
        let config = try String(contentsOf: paths.avds.appendingPathComponent(first.avdName + ".avd/config.ini"), encoding: .utf8)
        #expect(config.contains("hw.cpu.arch=arm64"))
        #expect(config.contains("hw.ramSize=4096"))
        #expect(config.contains("image.sysdir.1=\(paths.image(architecture: .arm64).path)/"))
        #expect(paths.environment["ANDROID_AVD_HOME"] == paths.avds.path)
        let args = AVDConfiguration.launchArguments(first, port: 5580)
        #expect(args.contains("-no-snapshot"))
        #expect(!args.contains("-writable-system"))
        #expect(!args.contains(first.name))
        var writable = first; writable.writableSystem = true
        #expect(!AVDConfiguration.launchArguments(writable, port: 5580).contains("-writable-system"))
        try AVDConfiguration.write(second, paths: paths, architecture: .arm64)
        let playConfig = try String(contentsOf: paths.avds.appendingPathComponent(second.avdName + ".avd/config.ini"), encoding: .utf8)
        #expect(playConfig.contains("tag.id=google_apis_playstore"))
        #expect(playConfig.contains("PlayStore.enabled=true"))
        #expect(playConfig.contains("image.sysdir.1=\(paths.image(flavor: .googlePlay, architecture: .arm64).path)/"))
    }
    @Test func migratesOldAOSPProfilesWithoutChangingTheirRootOrDataIdentity() throws {
        let old = DeviceProfile(rootEnabled: true, imageFlavor: .aosp)
        var json = try #require(JSONSerialization.jsonObject(with: JSONEncoder().encode(old)) as? [String: Any])
        json.removeValue(forKey: "imageFlavor")
        json.removeValue(forKey: "magiskEnabled")
        let decoded = try JSONDecoder().decode(DeviceProfile.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.imageFlavor == .aosp)
        #expect(decoded.rootEnabled)
        #expect(!decoded.magiskEnabled)
        #expect(decoded.avdName == old.avdName)
        #expect(try decoded.validated() == decoded)
        #expect(DeviceProfile().imageFlavor == .googlePlay)
    }
    @Test func playImagesRequireMagiskForSystemWrites() {
        #expect(throws: (any Error).self) { try DeviceProfile(rootEnabled: true).validated() }
        #expect(throws: (any Error).self) { try DeviceProfile(writableSystem: true).validated() }
        #expect(GoogleServicesVerification.isInstalled("package:/product/priv-app/Phonesky/Phonesky.apk\n"))
        #expect(!GoogleServicesVerification.isInstalled("Error: package not found"))
        #expect(!GoogleServicesVerification.isInstalled(""))
        for version in AndroidVersion.allCases {
            #expect(throws: Never.self) { try DeviceProfile(writableSystem: true, magiskEnabled: true, androidVersion: version).validated() }
            #expect(throws: Never.self) { try DeviceProfile(writableSystem: true, androidVersion: version, automaticRoot: true).validated() }
        }
    }
    @Test func rejectsConfigInjectionAndInvalidResources() {
        #expect(throws: (any Error).self) { try DeviceProfile(name: "Device\nhw.ramSize=99999").validated() }
        #expect(throws: (any Error).self) { try DeviceProfile(memoryMB: 0).validated() }
        #expect(throws: (any Error).self) { try DeviceProfile(cpuCount: 32).validated() }
    }
    @Test func rootMustBeVerifiedAsExactUID() {
        #expect(RootVerification.matches("0\n", enabled: true))
        #expect(RootVerification.matches("2000\r\n", enabled: false))
        #expect(!RootVerification.matches("adbd cannot run as root in production builds", enabled: true))
        #expect(!RootVerification.matches("0", enabled: false))
        #expect(!RootVerification.matches("1000", enabled: false))
        #expect(!RootVerification.matches("", enabled: true))
    }
    @Test func shellPathsCannotExecuteSubstitutions() async throws {
        let original = "a 'path' with $(printf bad) and `whoami`"
        let result = try await CommandRunner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", "printf '%s' " + ShellQuoting.quote(original)])
        #expect(result.output == original)
    }
}

@Suite("Child process lifecycle")
struct ProcessTests {
    @Test func drainsLargeOutputWithoutDeadlock() async throws {
        let result = try await CommandRunner.run(URL(fileURLWithPath: "/usr/bin/seq"), ["1", "40000"], timeout: 10)
        #expect(result.output.hasSuffix("40000\n"))
        #expect(result.output.count > 200_000)
    }
    @Test func timesOutHungProcess() async {
        let start = Date()
        do {
            _ = try await CommandRunner.run(URL(fileURLWithPath: "/bin/sleep"), ["5"], timeout: 0.2)
            Issue.record("Expected a timeout")
        } catch {
            #expect(error.localizedDescription.contains("timed out"))
        }
        #expect(Date().timeIntervalSince(start) < 3)
    }
    @Test func supportsCancellation() async {
        let task = Task { try await CommandRunner.run(URL(fileURLWithPath: "/bin/sleep"), ["10"]) }
        try? await Task.sleep(for: .milliseconds(200))
        task.cancel()
        do { _ = try await task.value; Issue.record("Expected cancellation") }
        catch { #expect(error is CancellationError) }
    }

    @Test @MainActor func rootLifecycleWithControlledADB() async throws {
        try await exerciseControlledADB(identityMatches: true)
    }
    @Test @MainActor func refusesToRootAnotherAVD() async throws {
        try await exerciseControlledADB(identityMatches: false)
    }
    @Test @MainActor func playImageVerifiesGooglePackagesWithoutCallingRoot() async throws {
        try await exerciseControlledADB(identityMatches: true, flavor: .googlePlay)
    }
    @Test @MainActor func refusesToReportPlayReadyWhenServicesAreMissing() async throws {
        try await exerciseControlledADB(identityMatches: true, flavor: .googlePlay, missingGooglePackage: true)
    }
    @Test @MainActor func verifiesMagiskSUWhileKeepingADBDUnprivileged() async throws {
        try await exerciseControlledADB(identityMatches: true, flavor: .googlePlay, magisk: true)
    }
    @Test @MainActor func deniedMagiskRequestDoesNotReportRoot() async throws {
        try await exerciseControlledADB(identityMatches: true, flavor: .googlePlay, magisk: true, rootDenied: true)
    }
    @Test @MainActor func missingManagerRejectsUnverifiedCachedAPK() async throws {
        try await exerciseControlledADB(identityMatches: true, flavor: .googlePlay, magisk: true, missingManager: true)
    }
    @Test @MainActor func playSystemWritesUseGlobalMountNamespace() async throws {
        try await exerciseControlledADB(identityMatches: true, flavor: .googlePlay, magisk: true, writable: true)
    }
    @Test @MainActor func incompleteMagiskSetupExplainsRequiredActionBeforeReboot() async throws {
        try await exerciseControlledADB(identityMatches: true, flavor: .googlePlay, magisk: true, writable: true, magiskEnvironmentReady: false)
    }
    @Test @MainActor func aospSystemWritesUseVerifiedRoot() async throws {
        try await exerciseControlledADB(identityMatches: true, writable: true)
    }
    @Test @MainActor func alreadyRootedAOSPDoesNotRestartADBD() async throws {
        try await exerciseControlledADB(identityMatches: true, initiallyRooted: true)
    }
    @Test(arguments: ["adb: unable to connect for root: closed", "error: device offline", "error: device 'emulator-5580' not found"])
    @MainActor func rootReconnectsAfterADBDClosesTransport(message: String) async throws {
        try await exerciseControlledADB(identityMatches: true, transientRootFailure: true, transientRootMessage: message)
    }
    @Test @MainActor func systemWritesMustBeVisibleOutsideRootNamespace() async throws {
        try await exerciseControlledADB(identityMatches: true, flavor: .googlePlay, magisk: true, writable: true, systemVisible: false)
    }

    @MainActor private func exerciseControlledADB(identityMatches: Bool, flavor: SystemImageFlavor = .aosp,
                                                  missingGooglePackage: Bool = false, magisk: Bool = false,
                                                  rootDenied: Bool = false, missingManager: Bool = false,
                                                  writable: Bool = false, systemVisible: Bool = true,
                                                  initiallyRooted: Bool = false, transientRootFailure: Bool = false,
                                                  magiskEnvironmentReady: Bool = true,
                                                  transientRootMessage: String = "adb: unable to connect for root: closed") async throws {
        let root = try temporaryDirectory(); defer { try? FileManager.default.removeItem(at: root) }
        let paths = RuntimePaths(root: root)
        try paths.prepareDirectories()
        for directory in [paths.emulator.deletingLastPathComponent(), paths.adb.deletingLastPathComponent(), paths.image(flavor: flavor)] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try Data().write(to: paths.image(flavor: flavor).appendingPathComponent("system.img"))
        try Data().write(to: paths.installationReceipt(for: flavor))
        let uid = root.appendingPathComponent("uid").path
        let pid = root.appendingPathComponent("pid").path
        let profile = DeviceProfile(rootEnabled: initiallyRooted, writableSystem: writable, imageFlavor: flavor, magiskEnabled: magisk)
        if magisk {
            try Data("stock ramdisk".utf8).write(to: paths.image(flavor: flavor).appendingPathComponent("ramdisk.img"))
            let patched = MagiskInstallation.ramdisk(paths: paths, profile: profile)
            try FileManager.default.createDirectory(at: patched.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("patched ramdisk".utf8).write(to: patched)
            let receipt = MagiskReceipt(deviceID: profile.id, version: MagiskInstallation.version,
                                         architecture: HostArchitecture.current.androidABI,
                                         sourceSHA256: MagiskInstallation.digest(paths.image(flavor: flavor).appendingPathComponent("ramdisk.img")),
                                         patchedSHA256: MagiskInstallation.digest(patched), installedAt: Date())
            try JSONEncoder().encode(receipt).write(to: MagiskInstallation.receipt(paths: paths, profile: profile))
        }
        if missingManager {
            let cache = paths.root.appendingPathComponent("tools/Magisk-v\(MagiskInstallation.version).apk")
            try FileManager.default.createDirectory(at: cache.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data("unverified APK".utf8).write(to: cache)
        }
        let rootCalls = root.appendingPathComponent("root-calls")
        let systemCalls = root.appendingPathComponent("system-calls")
        if flavor == .googlePlay { try "2000\n".write(toFile: uid, atomically: true, encoding: .utf8) }
        if initiallyRooted { try "0\n".write(toFile: uid, atomically: true, encoding: .utf8) }
        let reportedName = identityMatches ? profile.avdName : "another_avd"
        let emulatorScript = """
        #!/bin/sh
        if [ "$1" = "-accel-check" ]; then echo 'Hypervisor.Framework available'; exit 0; fi
        echo $$ > \(ShellQuoting.quote(pid))
        exec /bin/sleep 300
        """
        let adbScript = """
        #!/bin/sh
        [ "$1" = "-s" ] || exit 9
        shift 2
        case "$1" in
          root)
            if [ "\(transientRootFailure)" = true ] && [ ! -e \(ShellQuoting.quote(root.appendingPathComponent("root-disconnected").path)) ]; then
              touch \(ShellQuoting.quote(root.appendingPathComponent("root-disconnected").path))
              echo disconnected >> \(ShellQuoting.quote(rootCalls.path))
              echo \(ShellQuoting.quote(transientRootMessage)) >&2
              exit 1
            fi
            echo root >> \(ShellQuoting.quote(rootCalls.path)); echo 0 > \(ShellQuoting.quote(uid)); echo 'restarting adbd as root';;
          unroot) echo unroot >> \(ShellQuoting.quote(rootCalls.path)); echo 2000 > \(ShellQuoting.quote(uid)); echo 'restarting adbd as non root';;
          shell)
            case "$2" in
              getprop) echo 1;;
              id) cat \(ShellQuoting.quote(uid));;
              pm)
                if [ "$4" = "com.google.android.gms" ] && [ "\(missingGooglePackage)" = "true" ]; then exit 0; fi
                if [ "$4" = "com.topjohnwu.magisk" ] && [ "\(missingManager)" = "true" ]; then exit 1; fi
                echo "package:/product/priv-app/$4/base.apk";;
              am) echo 'Starting Play Store';;
              /debug_ramdisk/magisk) echo 30600;;
              cat)
                if [ "\(systemVisible)" = true ]; then echo "${3#/system/.mandroide-rw-check-}";
                else echo hidden; fi;;
              sync) :;;
              *MANDROID_MAGISK_ENV_READY*)
                if [ "\(magiskEnvironmentReady)" = true ]; then echo MANDROID_MAGISK_ENV_READY; fi;;
              *MANDROID_SYSTEM_OVERLAY_READY*)
                case "$2" in
                  *" su -M -c "*) echo master >> \(ShellQuoting.quote(systemCalls.path));;
                  *) echo adbd >> \(ShellQuoting.quote(systemCalls.path));;
                esac
                echo MANDROID_SYSTEM_OVERLAY_READY;;
              *".mandroide-rw-check-"*) echo cleanup >> \(ShellQuoting.quote(systemCalls.path));;
              *" su -c "*)
                if [ "\(rootDenied)" = "true" ]; then echo 'Permission denied'; exit 13; fi
                echo 0;;
              *) exit 11;;
            esac;;
          emu)
            if [ "$2" = "avd" ]; then echo \(ShellQuoting.quote(reportedName)); echo OK;
            else kill "$(cat \(ShellQuoting.quote(pid)))"; fi;;
          *) exit 10;;
        esac
        """
        for (file, script) in [(paths.emulator, emulatorScript), (paths.adb, adbScript)] {
            try script.write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        }
        let session = EmulatorSession(paths: paths)
        if missingManager {
            do {
                try await session.start(profile)
                Issue.record("Unverified manager APK must not be installed")
                await session.stop()
            } catch { #expect(error.localizedDescription.contains("incomplete")) }
            #expect(session.state == .stopped)
            #expect(!session.magiskAvailable)
            return
        }
        if missingGooglePackage {
            do {
                try await session.start(profile)
                Issue.record("Expected missing Play Services to fail startup")
                await session.stop()
            } catch { #expect(error.localizedDescription.contains("com.google.android.gms")) }
            #expect(session.state == .stopped)
            #expect(!session.googleServicesReady)
            #expect(!FileManager.default.fileExists(atPath: rootCalls.path))
            return
        }
        if !identityMatches {
            do {
                try await session.start(profile)
                Issue.record("Expected a device identity mismatch")
                await session.stop()
            } catch {
                #expect(error.localizedDescription.contains("does not match"))
            }
            #expect(session.state == .stopped)
            #expect(!FileManager.default.fileExists(atPath: uid))
            return
        }
        do {
            try await session.start(profile)
            #expect(session.state == .running)
            #expect(session.rootActive == (magisk ? nil : initiallyRooted))
            if initiallyRooted { #expect(!FileManager.default.fileExists(atPath: rootCalls.path)) }
            if flavor == .googlePlay {
                #expect(session.googleServicesReady)
                try await session.openPlayStore()
                if magisk {
                    #expect(session.magiskAvailable)
                    if rootDenied {
                        do {
                            try await session.verifyMagiskRoot()
                            Issue.record("Denied root must not report UID 0")
                        } catch { #expect(error.localizedDescription.contains("has not been granted su access")) }
                        #expect(session.rootActive == nil)
                        #expect(throws: (any Error).self) { try session.shellScript(root: true) }
                    } else {
                        try await session.verifyMagiskRoot()
                        #expect(session.rootActive == true)
                        #expect(try String(contentsOfFile: uid, encoding: .utf8) == "2000\n")
                        let script = try String(contentsOf: session.shellScript(root: true), encoding: .utf8)
                        #expect(script.contains(" shell /debug_ramdisk/magisk su\n"))
                    }
                }
                do {
                    try await session.setRoot(true)
                    Issue.record("Play images must refuse root before invoking ADB")
                } catch { #expect(error.localizedDescription.contains("do not support ADB root")) }
                #expect(!FileManager.default.fileExists(atPath: rootCalls.path))
            } else {
                try await session.setRoot(true)
                #expect(session.rootActive == true)
                if transientRootFailure {
                    #expect(try String(contentsOf: rootCalls, encoding: .utf8).hasSuffix("disconnected\nroot\n"))
                }
                try await session.setRoot(false)
                #expect(session.rootActive == false)
            }
            if writable {
                if !magiskEnvironmentReady {
                    do { _ = try await session.prepareSystemWriteBoot(); Issue.record("Incomplete setup must be reported before boot configuration") }
                    catch { #expect(error.localizedDescription.contains("Requires Additional Setup")) }
                    #expect(session.rootActive == true)
                    #expect(!FileManager.default.fileExists(atPath: systemCalls.path))
                    await session.stop()
                    #expect(session.state == .stopped)
                    return
                }
                if flavor == .aosp { try await session.setRoot(true) }
                if systemVisible {
                    _ = try await session.remountSystem()
                    #expect(session.systemWritable)
                } else {
                    do { _ = try await session.remountSystem(); Issue.record("Namespace mismatch must fail") }
                    catch { #expect(error.localizedDescription.contains("namespace")) }
                    #expect(!session.systemWritable)
                }
                let calls = try String(contentsOf: systemCalls, encoding: .utf8)
                #expect(calls.contains(flavor == .googlePlay ? "master" : "adbd"))
                #expect(calls.contains("cleanup"))
            } else if session.rootActive == true {
                do { _ = try await session.remountSystem(); Issue.record("System writes need opt-in") }
                catch { #expect(error.localizedDescription.contains("Enable Writable /system")) }
                #expect(!FileManager.default.fileExists(atPath: systemCalls.path))
            }
            await session.stop()
            #expect(session.state == .stopped)
            #expect(session.serial == nil)
            #expect(session.rootActive == nil)
            #expect(!session.systemWritable)
        } catch {
            await session.stop(); throw error
        }
    }
}
