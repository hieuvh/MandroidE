import CryptoKit
import Foundation

public struct MagiskReceipt: Codable, Sendable {
    public let deviceID: UUID
    public let version: String
    public let architecture: String
    public let sourceSHA256: String
    public let patchedSHA256: String
    public let installedAt: Date
}

public struct MagiskRelease: Sendable {
    public let version: String
    public let versionCode: String
    public let archive: SDKArchive
    public static func compatible(with version: AndroidVersion) -> Self {
        if version.rawValue < 35 {
            return Self(version: "26.4", versionCode: "26400", archive: SDKArchive(
                url: URL(string: "https://github.com/topjohnwu/Magisk/releases/download/v26.4/Magisk-v26.4.apk")!,
                size: 12_526_383, checksum: "543a96fe26c012d99baf3a3aa5a97b80508d67cc641af7c12ce9f7b226b2b889", checksumType: "sha256"))
        }
        return Self(version: MagiskInstallation.version, versionCode: "30600", archive: SDKArchive(
            url: MagiskInstallation.apkURL, size: MagiskInstallation.apkSize, checksum: MagiskInstallation.apkSHA256, checksumType: "sha256"))
    }
}

public enum MagiskInstallation {
    public static let version = "30.6"
    public static let apkSHA256 = "f1ffc3c9a5614c251ba6bada308163acc3c3d844cf01d33f55a8bc151adc34ce"
    public static let apkSize: Int64 = 12_919_431
    public static let apkURL = URL(string: "https://github.com/topjohnwu/Magisk/releases/download/v30.6/Magisk-v30.6.apk")!
    public static func directory(paths: RuntimePaths, profile: DeviceProfile) -> URL {
        paths.root.appendingPathComponent("magisk/\(profile.id.uuidString.lowercased())")
    }
    public static func ramdisk(paths: RuntimePaths, profile: DeviceProfile) -> URL {
        directory(paths: paths, profile: profile).appendingPathComponent("ramdisk.img")
    }
    public static func receipt(paths: RuntimePaths, profile: DeviceProfile) -> URL {
        directory(paths: paths, profile: profile).appendingPathComponent("receipt.json")
    }
    public static func validate(paths: RuntimePaths, profile: DeviceProfile) throws -> MagiskReceipt {
        let receipt = try JSONDecoder().decode(MagiskReceipt.self, from: Data(contentsOf: receipt(paths: paths, profile: profile)))
        let stockDigest = digest(paths.image(flavor: .googlePlay, version: profile.androidVersion).appendingPathComponent("ramdisk.img"))
        let patchedDigest = digest(ramdisk(paths: paths, profile: profile))
        guard profile.imageFlavor == .googlePlay, receipt.deviceID == profile.id,
              receipt.version == MagiskRelease.compatible(with: profile.androidVersion).version, receipt.architecture == HostArchitecture.current.androidABI,
              stockDigest.count == 64, patchedDigest.count == 64, stockDigest != patchedDigest,
              receipt.sourceSHA256 == stockDigest, receipt.patchedSHA256 == patchedDigest else {
            throw MandroidError.message("The Magisk ramdisk does not match the current device or runtime. Disable Magisk and reinstall the patch.")
        }
        return receipt
    }
    public static func isInstalled(paths: RuntimePaths, profile: DeviceProfile) -> Bool {
        (try? validate(paths: paths, profile: profile)) != nil
    }
    public static func digest(_ file: URL) -> String {
        guard let data = try? Data(contentsOf: file) else { return "" }
        return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}

public struct MagiskInstaller: Sendable {
    public let paths: RuntimePaths
    public init(paths: RuntimePaths) { self.paths = paths }

    public func install(profile: DeviceProfile, serial: String,
                        onProgress: @escaping @Sendable (String) -> Void) async throws {
        guard profile.imageFlavor == .googlePlay, !profile.magiskEnabled else {
            throw MandroidError.message("Start the Google Play device with its original ramdisk before installing Magisk.")
        }
        try paths.prepareDirectories()
        let identity = try await adb(serial, ["emu", "avd", "name"])
        guard identity.output.split(whereSeparator: \.isNewline).first.map(String.init) == profile.avdName else {
            throw MandroidError.message("The ADB device does not match the device selected for Magisk installation.")
        }
        let abi = try await adb(serial, ["shell", "getprop", "ro.product.cpu.abi"])
        let api = try await adb(serial, ["shell", "getprop", "ro.build.version.sdk"])
        guard abi.output.trimmingCharacters(in: .whitespacesAndNewlines) == HostArchitecture.current.androidABI,
              api.output.trimmingCharacters(in: .whitespacesAndNewlines) == String(profile.androidVersion.rawValue) else {
            throw MandroidError.message("The running Android version or architecture does not match the profile selected for root setup.")
        }
        let release = MagiskRelease.compatible(with: profile.androidVersion)
        let cache = paths.root.appendingPathComponent("tools")
        try FileManager.default.createDirectory(at: cache, withIntermediateDirectories: true)
        let apk = cache.appendingPathComponent("Magisk-v\(release.version).apk")
        let archive = release.archive
        if (try? RuntimeInstaller.verify(apk, archive: archive)) == nil {
            onProgress("Downloading Magisk \(release.version) from the official source…")
            let (temporary, response) = try await URLSession.shared.download(from: archive.url)
            defer { try? FileManager.default.removeItem(at: temporary) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else {
                throw MandroidError.message("Unable to download Magisk from its official GitHub repository.")
            }
            try RuntimeInstaller.verify(temporary, archive: archive)
            try Data(contentsOf: temporary).write(to: apk, options: .atomic)
        }
        onProgress("Preparing the ramdisk and verifying SHA-256…")
        let staging = paths.root.appendingPathComponent(".staging/magisk-\(UUID().uuidString)")
        try FileTransaction.validate(staging.appendingPathComponent("entry"), inside: paths.root)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        var keepRecoveryFiles = false
        defer { if !keepRecoveryFiles { try? FileManager.default.removeItem(at: staging) } }
        let tools = staging.appendingPathComponent("tools")
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        _ = try await CommandRunner.run(URL(fileURLWithPath: "/usr/bin/unzip"),
                                        ["-qo", apk.path, "lib/\(HostArchitecture.current.androidABI)/*", "assets/boot_patch.sh",
                                         "assets/util_functions.sh", "assets/stub.apk", "-d", tools.path], timeout: 30)
        let payload = staging.appendingPathComponent("payload")
        try FileManager.default.createDirectory(at: payload, withIntermediateDirectories: true)
        var binaries: [String] = []
        for name in ["busybox", "magiskboot", "magiskinit", "magisk", "magisk32", "magisk64", "init-ld", "magiskpolicy"] {
            let source = tools.appendingPathComponent("lib/\(HostArchitecture.current.androidABI)/lib\(name).so")
            guard FileManager.default.fileExists(atPath: source.path) else { continue }
            try FileManager.default.copyItem(at: source, to: payload.appendingPathComponent(name))
            binaries.append(name)
        }
        guard Set(["busybox", "magiskboot", "magiskinit", "magiskpolicy"]).isSubset(of: Set(binaries)),
              binaries.contains("magisk") || binaries.contains("magisk64") else { throw MandroidError.message("The Magisk APK is missing ramdisk patching tools.") }
        for name in ["boot_patch.sh", "util_functions.sh", "stub.apk"] {
            try FileManager.default.copyItem(at: tools.appendingPathComponent("assets/\(name)"), to: payload.appendingPathComponent(name))
        }
        let stock = paths.image(flavor: .googlePlay, version: profile.androidVersion).appendingPathComponent("ramdisk.img")
        let sourceDigest = MagiskInstallation.digest(stock)
        let stockData = try Data(contentsOf: stock)
        let compression = stockData.starts(with: [0x1f, 0x8b]) ? "gzip" : "lz4_legacy"
        let fakeBoot = try MagiskBootImage.make(from: stockData)
        try fakeBoot.write(to: payload.appendingPathComponent("fakeboot.img"))
        try Self.patchScript.write(to: payload.appendingPathComponent("patch.sh"), atomically: true, encoding: .utf8)
        let remote = "/data/local/tmp/mandroide-magisk-" + UUID().uuidString.lowercased()
        do {
            _ = try await adb(serial, ["shell", "mkdir", "-p", remote])
            for name in binaries + ["boot_patch.sh", "util_functions.sh", "stub.apk", "fakeboot.img", "patch.sh"] {
                try Task.checkCancellation()
                _ = try await adb(serial, ["push", payload.appendingPathComponent(name).path, remote + "/" + name], timeout: 45)
            }
            onProgress("Patching the ramdisk with Magisk tools inside Android…")
            let patched = try await adb(serial, ["shell", "sh", remote + "/patch.sh", compression], timeout: 120)
            onProgress(patched.output)
            let newRamdisk = staging.appendingPathComponent("ramdisk.img")
            _ = try await adb(serial, ["pull", remote + "/patched-ramdisk.img", newRamdisk.path], timeout: 45)
            let size = try Data(contentsOf: newRamdisk).count
            guard size > 100_000, size < 33_554_432, sourceDigest == MagiskInstallation.digest(stock),
                  MagiskInstallation.digest(newRamdisk) != sourceDigest else {
                throw MandroidError.message("The Magisk ramdisk is invalid. The original ramdisk is preserved.")
            }
            onProgress("Installing the Magisk manager app…")
            let installed = try await adb(serial, ["install", "-r", apk.path], timeout: 90)
            guard installed.output.split(whereSeparator: \.isNewline).contains("Success") else {
                throw MandroidError.message(installed.output)
            }
            try Task.checkCancellation()
            let receipt = MagiskReceipt(deviceID: profile.id, version: release.version,
                                         architecture: HostArchitecture.current.androidABI, sourceSHA256: sourceDigest,
                                         patchedSHA256: MagiskInstallation.digest(newRamdisk), installedAt: Date())
            do {
                try RuntimeCommitter.commit(stagedSDK: staging, sdk: MagiskInstallation.directory(paths: paths, profile: profile),
                                            components: ["ramdisk.img"], receipt: JSONEncoder().encode(receipt),
                                            receiptURL: MagiskInstallation.receipt(paths: paths, profile: profile),
                                            dataRoot: paths.root)
            } catch let error as RuntimeRecoveryError { keepRecoveryFiles = true; throw error }
        } catch {
            _ = try? await Task { try await self.adb(serial, ["shell", "rm", "-rf", remote]) }.value
            throw error
        }
        _ = try? await adb(serial, ["shell", "rm", "-rf", remote])
        onProgress("Saved a private Magisk ramdisk for this device. The original Google Play ramdisk is preserved.")
    }

    private func adb(_ serial: String, _ arguments: [String], timeout: TimeInterval = 30) async throws -> CommandResult {
        try await CommandRunner.run(paths.adb, ["-s", serial] + arguments, environment: paths.environment, timeout: timeout)
    }

    static let patchScript = #"""
    #!/system/bin/sh
    set -eu
    cd "${0%/*}"
    chmod 0755 busybox magiskboot magiskinit magiskpolicy
    for file in magisk magisk32 magisk64 init-ld; do [ ! -f "$file" ] || chmod 0755 "$file"; done
    if [ "${MANDROIDE_BUSYBOX:-}" != 1 ]; then
      export MANDROIDE_BUSYBOX=1 ASH_STANDALONE=1
      exec ./busybox sh ./patch.sh "$@"
    fi
    export BOOTMODE=true KEEPVERITY=true KEEPFORCEENCRYPT=true PATCHVBMETAFLAG=false RECOVERYMODE=false
    sh ./boot_patch.sh ./fakeboot.img
    test -s new-boot.img
    ./magiskboot unpack new-boot.img
    status=0
    ./magiskboot cpio ramdisk.cpio test || status=$?
    [ "$((status & 3))" = 1 ] || { echo 'Magisk patch verification failed'; exit 1; }
    ./magiskboot compress="${1:-lz4_legacy}" ramdisk.cpio patched-ramdisk.img
    test -s patched-ramdisk.img
    echo 'MANDROIDE_MAGISK_PATCH_OK'
    """#
}
