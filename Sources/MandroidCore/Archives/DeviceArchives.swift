import CryptoKit
import Darwin
import Foundation

public struct DeviceArchiveProgress: Sendable {
    public let message: String
    public let fraction: Double?
    public init(_ message: String, fraction: Double? = nil) { self.message = message; self.fraction = fraction }
}

public struct DeviceBackupManifest: Codable, Sendable {
    public struct File: Codable, Sendable {
        public let path: String
        public let size: Int64
        public let sha256: String
    }
    public let formatVersion: Int
    public let createdAt: Date
    public let profile: DeviceProfile
    public let architecture: String
    public let systemImage: SDKPackage
    public let magisk: MagiskReceipt?
    public let files: [File]
    public var totalBytes: Int64 { files.reduce(0) { $0 + $1.size } }
}

/// The app holds RuntimeDataLock and supplies its current session identity.
/// Disk work runs on this actor, never on the main actor. Only one archive
/// operation may be in flight, including while qemu-img suspends this actor.
public actor DeviceArchiveService {
    public typealias Progress = @Sendable (DeviceArchiveProgress) -> Void
    private let paths: RuntimePaths
    private var busy = false
    public init(paths: RuntimePaths) { self.paths = paths }

    public func backup(id: UUID, to destination: URL, activeDeviceID: UUID? = nil,
                       onProgress: @escaping Progress = { _ in }) async throws -> DeviceBackupManifest {
        try begin(activeDeviceID); defer { busy = false }
        let profile = try sourceProfile(id)
        try await assertStopped(profile)
        let parent = destination.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL
        let final = parent.appendingPathComponent(destination.lastPathComponent)
        let dataRoot = paths.root.resolvingSymlinksInPath().standardizedFileURL.path
        guard final.path != dataRoot, !final.path.hasPrefix(dataRoot + "/"),
              final.pathExtension.lowercased() == "mandroidebackup", !FileTransaction.exists(final) else {
            throw MandroidError.message("Choose a new backup name ending in .mandroidebackup outside the MandroidE data folder.")
        }
        let temporary = parent.appendingPathComponent(".\(UUID().uuidString).mandroidebackup.partial")
        try FileManager.default.createDirectory(at: temporary, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: temporary) }
        let manifest = try await buildPayload(profile, at: temporary, onProgress: onProgress)
        try Task.checkCancellation()
        try JSONEncoder().encode(manifest).write(to: temporary.appendingPathComponent("manifest.json"), options: .atomic)
        // Publish on the same volume without ever replacing an older backup.
        guard renameatx_np(AT_FDCWD, temporary.path, AT_FDCWD, final.path, UInt32(RENAME_EXCL)) == 0 else {
            throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno))
        }
        onProgress(DeviceArchiveProgress("Backed up \(profile.name).", fraction: 1))
        return manifest
    }

    public func restore(from backup: URL, name: String, replacingID: UUID? = nil, activeDeviceID: UUID? = nil,
                        onProgress: @escaping Progress = { _ in }) async throws -> DeviceProfile {
        try begin(activeDeviceID); defer { busy = false }
        let source = backup.resolvingSymlinksInPath().standardizedFileURL
        let manifest = try Self.inspect(source)
        try validateRuntime(manifest)
        if let replacingID { try await assertStopped(sourceProfile(replacingID)) }
        let stage = try stagingDirectory()
        var preserve = false
        defer { if !preserve { try? FileManager.default.removeItem(at: stage) } }
        do {
            let payload = stage.appendingPathComponent("payload")
            try Self.checkCapacity(stage, bytes: manifest.totalBytes)
            var done: Int64 = 0
            for entry in manifest.files {
                try Task.checkCancellation()
                let file = source.appendingPathComponent(entry.path)
                try FileTransaction.validate(file, inside: source)
                onProgress(DeviceArchiveProgress("Restoring and verifying \(entry.path)…", fraction: Double(done) / Double(max(1, manifest.totalBytes))))
                let copied = try Self.copy(file, to: payload.appendingPathComponent(entry.path), relative: entry.path)
                guard copied.size == entry.size, copied.sha256 == entry.sha256 else {
                    throw MandroidError.message("The backup is corrupt or has changed: \(entry.path). Device data has not been replaced.")
                }
                if entry.path.hasPrefix("avd/"), Self.diskNames.contains(String(entry.path.dropFirst(4))) {
                    guard try !Self.isQCOW(payload.appendingPathComponent(entry.path)) else { throw MandroidError.message("Backup disk images must be standalone raw images.") }
                }
                done += entry.size
            }
            return try install(manifest, payload: payload, stage: stage, name: name, replacingID: replacingID, onProgress: onProgress)
        } catch let error as RuntimeRecoveryError { preserve = true; throw error }
    }

    public func clone(id: UUID, name: String, activeDeviceID: UUID? = nil,
                      onProgress: @escaping Progress = { _ in }) async throws -> DeviceProfile {
        try begin(activeDeviceID); defer { busy = false }
        let profile = try sourceProfile(id)
        try await assertStopped(profile)
        let stage = try stagingDirectory()
        var preserve = false
        defer { if !preserve { try? FileManager.default.removeItem(at: stage) } }
        do {
            let payload = stage.appendingPathComponent("payload")
            let manifest = try await buildPayload(profile, at: payload, onProgress: onProgress)
            return try install(manifest, payload: payload, stage: stage, name: name, replacingID: nil, onProgress: onProgress)
        } catch let error as RuntimeRecoveryError { preserve = true; throw error }
    }

    /// A bounded metadata read for the restore preview. Payload hashes are
    /// checked while copying to private staging, before any existing data moves.
    public nonisolated static func inspect(_ backup: URL) throws -> DeviceBackupManifest {
        let directory = backup.resolvingSymlinksInPath().standardizedFileURL
        let file = directory.appendingPathComponent("manifest.json")
        try FileTransaction.validate(file, inside: directory)
        let size = try regularSize(file)
        guard size <= 4_194_304 else { throw MandroidError.message("The backup manifest is too large.") }
        let manifest = try JSONDecoder().decode(DeviceBackupManifest.self, from: Data(contentsOf: file))
        _ = try manifest.profile.validated()
        let architecture: HostArchitecture
        switch manifest.architecture {
        case HostArchitecture.arm64.androidABI: architecture = .arm64
        case HostArchitecture.intel.androidABI: architecture = .intel
        default: throw MandroidError.message("Unsupported backup architecture.")
        }
        guard [1, 2, 3].contains(manifest.formatVersion), manifest.files.count <= 10_000,
              manifest.files.contains(where: { $0.path == "avd/userdata-qemu.img" }),
              Set(manifest.files.map(\.path)).count == manifest.files.count,
              manifest.systemImage.id == manifest.profile.imageFlavor.packageID(architecture: architecture, version: manifest.profile.androidVersion) else {
            throw MandroidError.message("Invalid backup format or configuration.")
        }
        var total: Int64 = 0
        for entry in manifest.files {
            guard validPayloadPath(entry.path), (0...137_438_953_472).contains(entry.size),
                  entry.path != "magisk/ramdisk.img" || entry.size <= 67_108_864,
                  entry.sha256.count == 64, entry.sha256.allSatisfy({ $0.isASCII && $0.isHexDigit }) else {
                throw MandroidError.message("Invalid backup path, size, or checksum.")
            }
            total += entry.size
            guard total <= 549_755_813_888 else { throw MandroidError.message("The backup exceeds the 512 GB limit.") }
            let source = directory.appendingPathComponent(entry.path)
            try FileTransaction.validate(source, inside: directory)
            guard try regularSize(source) == entry.size else { throw MandroidError.message("A backup file is missing or has the wrong size: \(entry.path)") }
        }
        let hasPatch = manifest.files.contains { $0.path == "magisk/ramdisk.img" }
        guard hasPatch == (manifest.magisk != nil), !manifest.profile.magiskEnabled || hasPatch,
              !hasPatch || manifest.profile.imageFlavor == .googlePlay else {
            throw MandroidError.message("The backup is missing a Magisk ramdisk or receipt.")
        }
        return manifest
    }

    private func begin(_ active: UUID?) throws {
        guard !busy, active == nil else { throw MandroidError.message("Stop the device and wait for the current operation to finish before backing up, restoring, or cloning.") }
        busy = true
    }
    private func sourceProfile(_ id: UUID) throws -> DeviceProfile {
        guard let profile = try ProfileStore(paths: paths).load().first(where: { $0.id == id }) else { throw MandroidError.message("The device is no longer in the library.") }
        return profile
    }
    private func assertStopped(_ profile: DeviceProfile) async throws {
        // An emulator can survive an app crash. Do not rely only on the new
        // app session's state before copying or replacing that AVD's files.
        for attempt in 0..<4 {
            let list = try await CommandRunner.run(paths.adb, ["devices"], environment: paths.environment, timeout: 10)
            guard list.output.contains("List of devices attached") else { throw MandroidError.message("Unable to verify the device state before processing its data.") }
            var unknownEmulator = false
            for line in list.output.split(whereSeparator: \.isNewline) {
                let fields = line.split(whereSeparator: \.isWhitespace)
                guard fields.count >= 2, fields[0].hasPrefix("emulator-") else { continue }
                guard fields[1] == "device" else { unknownEmulator = true; continue }
                let identity = try await CommandRunner.run(paths.adb, ["-s", String(fields[0]), "emu", "avd", "name"], environment: paths.environment, timeout: 5, check: false)
                guard identity.status == 0, let name = identity.output.split(whereSeparator: \.isNewline).first else { unknownEmulator = true; continue }
                if name == profile.avdName { throw MandroidError.message("\(profile.name) is still running. Stop it before backing up, cloning, or replacing data.") }
            }
            if !unknownEmulator { return }
            if attempt < 3 { try await Task.sleep(for: .milliseconds(500)) }
        }
        throw MandroidError.message("An emulator's state could not be verified. Stop any emulator that is starting or disconnected, then try again.")
    }
    private func stagingDirectory() throws -> URL {
        let directory = paths.root.appendingPathComponent(".staging/archive-\(UUID())")
        try FileTransaction.validate(directory.appendingPathComponent("entry"), inside: paths.root)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
    private func imagePackage(_ profile: DeviceProfile) throws -> SDKPackage {
        let receipt = try JSONDecoder().decode(RuntimeReceipt.self, from: Data(contentsOf: paths.installationReceipt(for: profile.imageFlavor, version: profile.androidVersion)))
        guard try receipt.plan.imageFlavor() == profile.imageFlavor, try receipt.plan.androidVersion() == profile.androidVersion,
              let image = receipt.plan.packages.first(where: { $0.id == profile.imageFlavor.packageID(version: profile.androidVersion) }),
              paths.isInstalled(for: profile.imageFlavor, version: profile.androidVersion) else {
            throw MandroidError.message("A matching installed runtime is required to process device data.")
        }
        return image
    }
    private func validateRuntime(_ manifest: DeviceBackupManifest) throws {
        guard manifest.architecture == HostArchitecture.current.androidABI else { throw MandroidError.message("The backup architecture does not match this Mac.") }
        let installed = try imagePackage(manifest.profile)
        guard installed.revision == manifest.systemImage.revision, installed.archive == manifest.systemImage.archive else {
            throw MandroidError.message("The exact \(manifest.profile.androidVersion.title) \(manifest.profile.imageFlavor.title) runtime revision \(manifest.systemImage.revision) used for this backup is required. Device data has not been replaced.")
        }
    }

    private func buildPayload(_ profile: DeviceProfile, at directory: URL, onProgress: @escaping Progress) async throws -> DeviceBackupManifest {
        let image = try imagePackage(profile)
        let avd = paths.avds.appendingPathComponent(profile.avdName + ".avd")
        try FileTransaction.validate(avd.appendingPathComponent("entry"), inside: paths.root)
        let output = directory.appendingPathComponent("avd")
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        var files: [DeviceBackupManifest.File] = []
        for name in Self.diskNames.sorted() {
            let base = avd.appendingPathComponent(name), overlay = avd.appendingPathComponent(name + ".qcow2")
            let source = FileTransaction.exists(overlay) ? overlay : base
            guard FileTransaction.exists(source) else { continue }
            try FileTransaction.validate(source, inside: avd)
            try Self.checkCapacity(directory, bytes: try Self.virtualSize(source))
            let destination = output.appendingPathComponent(name)
            onProgress(DeviceArchiveProgress("Backing up disk image \(name)…"))
            if try Self.isQCOW(source) {
                try Self.validateBackingChain(source, inside: avd)
                let tool = paths.sdk.appendingPathComponent("emulator/qemu-img")
                guard FileManager.default.isExecutableFile(atPath: tool.path) else { throw MandroidError.message("The runtime is missing qemu-img to consolidate backup disk images.") }
                _ = try await CommandRunner.run(tool, ["convert", "-f", "qcow2", "-O", "raw", "-S", "4096", source.path, destination.path], timeout: 3600)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: destination.path)
                let entry = try Self.hash(destination, relative: "avd/" + name)
                guard entry.size == (try Self.virtualSize(source)), try !Self.isQCOW(destination) else {
                    throw MandroidError.message("Unable to fully consolidate disk image \(name).")
                }
                files.append(entry)
            } else { files.append(try Self.copy(source, to: destination, relative: "avd/" + name)) }
        }
        guard files.contains(where: { $0.path == "avd/userdata-qemu.img" }) else { throw MandroidError.message("This device has no Android data to back up. Start it once, then stop it first.") }
        for name in ["data", "modem_simulator"] {
            let tree = avd.appendingPathComponent(name)
            if FileTransaction.exists(tree) {
                for source in try Self.regularFiles(in: tree, confinedTo: avd) {
                    let relative = String(source.path.dropFirst(avd.path.count + 1))
                    files.append(try Self.copy(source, to: output.appendingPathComponent(relative), relative: "avd/" + relative))
                }
            }
        }
        let patchDirectory = MagiskInstallation.directory(paths: paths, profile: profile)
        var magisk: MagiskReceipt?
        if FileTransaction.exists(patchDirectory) {
            try FileTransaction.validate(patchDirectory.appendingPathComponent("receipt.json"), inside: paths.root)
            guard try Self.regularSize(MagiskInstallation.ramdisk(paths: paths, profile: profile)) <= 67_108_864 else {
                throw MandroidError.message("The Magisk ramdisk exceeds the 64 MB backup limit.")
            }
            magisk = try MagiskInstallation.validate(paths: paths, profile: profile)
            files.append(try Self.copy(MagiskInstallation.ramdisk(paths: paths, profile: profile), to: directory.appendingPathComponent("magisk/ramdisk.img"), relative: "magisk/ramdisk.img"))
        }
        guard !profile.magiskEnabled || magisk != nil else { throw MandroidError.message("The device's Magisk patch is missing from the backup source.") }
        guard files.count <= 10_000 else { throw MandroidError.message("The device has too many host files to back up.") }
        try Task.checkCancellation()
        return DeviceBackupManifest(formatVersion: 3, createdAt: Date(), profile: profile, architecture: HostArchitecture.current.androidABI,
                                    systemImage: image, magisk: magisk, files: files.sorted { $0.path < $1.path })
    }

    private func install(_ manifest: DeviceBackupManifest, payload: URL, stage: URL, name: String, replacingID: UUID?, onProgress: Progress) throws -> DeviceProfile {
        try validateRuntime(manifest)
        var profiles = try ProfileStore(paths: paths).load()
        if let replacingID {
            guard let target = profiles.first(where: { $0.id == replacingID }), target.imageFlavor == manifest.profile.imageFlavor,
                  target.androidVersion == manifest.profile.androidVersion else { throw MandroidError.message("Data can only be replaced on a device with the same Android version and image type.") }
        }
        var restored = manifest.profile
        restored.id = replacingID ?? UUID(); restored.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        _ = try restored.validated()
        let finalAVD = paths.avds.appendingPathComponent(restored.avdName + ".avd")
        let finalDescriptor = paths.avds.appendingPathComponent(restored.avdName + ".ini")
        let finalPatch = MagiskInstallation.directory(paths: paths, profile: restored)
        if replacingID == nil {
            guard !FileTransaction.exists(finalAVD), !FileTransaction.exists(finalDescriptor), !FileTransaction.exists(finalPatch), !profiles.contains(where: { $0.id == restored.id }) else {
                throw MandroidError.message("The new device identifier already exists.")
            }
        }
        let stagedAVDs = stage.appendingPathComponent("avd")
        try FileManager.default.createDirectory(at: stagedAVDs, withIntermediateDirectories: true)
        let stagedAVD = stagedAVDs.appendingPathComponent(restored.avdName + ".avd")
        try FileManager.default.moveItem(at: payload.appendingPathComponent("avd"), to: stagedAVD)
        try AVDConfiguration.write(restored, paths: paths, stagingAVDs: stagedAVDs)
        var patchSource: URL?
        if let receipt = manifest.magisk {
            let patch = payload.appendingPathComponent("magisk")
            let digest = try Self.hash(patch.appendingPathComponent("ramdisk.img"), relative: "magisk/ramdisk.img").sha256
            let stock = try Self.hash(paths.image(flavor: restored.imageFlavor, version: restored.androidVersion).appendingPathComponent("ramdisk.img"), relative: "stock ramdisk").sha256
            guard receipt.deviceID == manifest.profile.id, receipt.architecture == manifest.architecture,
                  receipt.version == MagiskRelease.compatible(with: restored.androidVersion).version,
                  receipt.patchedSHA256 == digest, receipt.sourceSHA256 == stock, stock.count == 64, stock != digest else {
                throw MandroidError.message("The Magisk patch does not match the backup or runtime.")
            }
            let remapped = MagiskReceipt(deviceID: restored.id, version: receipt.version, architecture: receipt.architecture,
                                        sourceSHA256: receipt.sourceSHA256, patchedSHA256: receipt.patchedSHA256, installedAt: receipt.installedAt)
            try JSONEncoder().encode(remapped).write(to: patch.appendingPathComponent("receipt.json"), options: .atomic)
            patchSource = patch
        }
        var changes: [FileTransaction.Change] = [.init(source: stagedAVD, destination: finalAVD),
            .init(source: stagedAVDs.appendingPathComponent(restored.avdName + ".ini"), destination: finalDescriptor)]
        if patchSource != nil || FileTransaction.exists(finalPatch) { changes.append(.init(source: patchSource, destination: finalPatch)) }
        if replacingID != nil {
            let frida = paths.root.appendingPathComponent("frida/\(restored.id.uuidString.lowercased())")
            if FileTransaction.exists(frida) { changes.append(.init(source: nil, destination: frida)) }
            profiles.removeAll { $0.id == restored.id }
        }
        profiles.append(restored)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try Task.checkCancellation()
        var transaction = try FileTransaction(root: paths.root, changes: changes, metadata: encoder.encode(profiles), metadataURL: paths.profiles, label: "Restore / clone \(restored.name)")
        onProgress(DeviceArchiveProgress("Saving device \(restored.name)…"))
        try transaction.commit()
        onProgress(DeviceArchiveProgress("Created / restored \(restored.name).", fraction: 1))
        return restored
    }

    private nonisolated static let diskNames: Set<String> = ["userdata-qemu.img", "encryptionkey.img", "sdcard.img"]
    private nonisolated static func validPayloadPath(_ path: String) -> Bool {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false)
        guard (2...64).contains(parts.count), parts.allSatisfy({ !$0.isEmpty && $0 != "." && $0 != ".." && !$0.contains("\\") && !$0.contains("\0") }) else { return false }
        if path == "magisk/ramdisk.img" { return true }
        guard parts[0] == "avd" else { return false }
        return parts.count == 2 && diskNames.contains(String(parts[1])) || parts.count >= 3 && ["data", "modem_simulator"].contains(parts[1])
    }
    private nonisolated static func regularSize(_ file: URL) throws -> Int64 {
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        guard attributes[.type] as? FileAttributeType == .typeRegular, let size = attributes[.size] as? NSNumber else {
            throw MandroidError.message("Only regular files are accepted in a backup: \(file.lastPathComponent)")
        }
        return size.int64Value
    }
    private nonisolated static func checkCapacity(_ directory: URL, bytes: Int64) throws {
        // statfs avoids a synchronous CacheDelete XPC request, which can block
        // the cooperative thread pool when archive operations run in parallel.
        var volume = statfs()
        guard statfs(directory.path, &volume) == 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let available = UInt64(volume.f_bavail) * UInt64(volume.f_bsize)
        if available < UInt64(bytes + 268_435_456) { throw MandroidError.message("Not enough free space for the backup or restored device.") }
    }
    private nonisolated static func regularFiles(in directory: URL, confinedTo root: URL) throws -> [URL] {
        try FileTransaction.validate(directory, inside: root)
        var files: [URL] = []
        for item in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) {
            let file = directory.appendingPathComponent(item.lastPathComponent)
            try FileTransaction.validate(file, inside: root)
            let type = try FileManager.default.attributesOfItem(atPath: file.path)[.type] as? FileAttributeType
            if type == .typeDirectory { files += try regularFiles(in: file, confinedTo: root) }
            else { _ = try regularSize(file); files.append(file) }
        }
        return files.sorted { $0.path < $1.path }
    }
    private nonisolated static func hash(_ source: URL, relative: String) throws -> DeviceBackupManifest.File { try copy(source, to: nil, relative: relative) }
    private nonisolated static func copy(_ source: URL, to destination: URL?, relative: String) throws -> DeviceBackupManifest.File {
        let size = try regularSize(source)
        let descriptor = open(source.path, O_RDONLY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        let input = FileHandle(fileDescriptor: descriptor, closeOnDealloc: true)
        defer { try? input.close() }
        var output: FileHandle?
        if let destination {
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            let fd = open(destination.path, O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0o600)
            guard fd >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
            output = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
        }
        defer { try? output?.close() }
        var hash = SHA256(), count: Int64 = 0
        let zero = Data(repeating: 0, count: 1_048_576)
        while let chunk = try input.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            count += Int64(chunk.count)
            guard count <= size else { throw MandroidError.message("A file changed during backup: \(relative)") }
            hash.update(data: chunk)
            if let output {
                if chunk == zero.prefix(chunk.count) { try output.seek(toOffset: UInt64(count)) }
                else { try output.write(contentsOf: chunk) }
            }
        }
        guard count == size else { throw MandroidError.message("A file was not fully copied: \(relative)") }
        try output?.truncate(atOffset: UInt64(count)); try output?.synchronize()
        return .init(path: relative, size: size, sha256: hash.finalize().map { String(format: "%02x", $0) }.joined())
    }

    private nonisolated static func header(_ file: URL) throws -> Data {
        _ = try regularSize(file)
        let handle = try FileHandle(forReadingFrom: file); defer { try? handle.close() }
        return try handle.read(upToCount: 104) ?? Data()
    }
    private nonisolated static func isQCOW(_ file: URL) throws -> Bool { try header(file).starts(with: [0x51, 0x46, 0x49, 0xfb]) }
    private nonisolated static func integer(_ data: Data, _ start: Int, _ length: Int) -> UInt64 {
        data[start..<(start + length)].reduce(0) { ($0 << 8) | UInt64($1) }
    }
    private nonisolated static func virtualSize(_ file: URL) throws -> Int64 {
        let data = try header(file)
        guard data.starts(with: [0x51, 0x46, 0x49, 0xfb]) else { return try regularSize(file) }
        guard data.count >= 72, integer(data, 24, 8) <= 137_438_953_472 else { throw MandroidError.message("The QCOW2 image is invalid or too large.") }
        return Int64(integer(data, 24, 8))
    }
    private nonisolated static func validateBackingChain(_ first: URL, inside avd: URL) throws {
        var file = first, visited: Set<String> = []
        for _ in 0..<16 {
            try FileTransaction.validate(file, inside: avd)
            guard visited.insert(file.standardizedFileURL.path).inserted else { throw MandroidError.message("The disk image chain contains a cycle.") }
            let data = try header(file)
            guard data.starts(with: [0x51, 0x46, 0x49, 0xfb]) else { return }
            guard data.count >= 72, [2, 3].contains(integer(data, 4, 4)), integer(data, 32, 4) == 0,
                  integer(data, 4, 4) != 3 || data.count >= 104 && integer(data, 72, 8) & 4 == 0 else {
                throw MandroidError.message("This QCOW2 format is not supported for backup.")
            }
            let offset = integer(data, 8, 8), length = integer(data, 16, 4)
            if offset == 0, length == 0 { return }
            guard offset >= 72, length > 0, length <= 4096, offset <= UInt64(try regularSize(file)),
                  offset + length <= UInt64(try regularSize(file)) else { throw MandroidError.message("Invalid QCOW2 backing image path.") }
            let handle = try FileHandle(forReadingFrom: file)
            let backing: Data
            do { try handle.seek(toOffset: offset); backing = try handle.read(upToCount: Int(length)) ?? Data(); try handle.close() }
            catch { try? handle.close(); throw error }
            guard let name = String(data: backing, encoding: .utf8), !name.contains("\0"), !name.isEmpty else { throw MandroidError.message("Invalid QCOW2 backing image.") }
            file = name.hasPrefix("/") ? URL(fileURLWithPath: name) : file.deletingLastPathComponent().appendingPathComponent(name).standardizedFileURL
        }
        throw MandroidError.message("The QCOW2 backing image chain is too long.")
    }
}
