import CryptoKit
import Foundation

public struct InstallProgress: Sendable {
    public let message: String
    public let fraction: Double
    public init(message: String, fraction: Double) { self.message = message; self.fraction = fraction }
}

public struct RuntimeReceipt: Codable, Sendable {
    public let plan: RuntimePlan
    public let acceptedAt: Date
}

public struct RuntimeInstaller: Sendable {
    public let paths: RuntimePaths
    public init(paths: RuntimePaths) { self.paths = paths }

    public func licensesAccepted(for plan: RuntimePlan) -> Bool {
        plan.licenses.allSatisfy { license in
            guard !license.id.isEmpty, license.id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }),
                  let accepted = try? String(contentsOf: paths.sdk.appendingPathComponent("licenses/\(license.id)"), encoding: .utf8) else { return false }
            let hash = Insecure.SHA1.hash(data: Data(license.text.utf8)).map { String(format: "%02x", $0) }.joined()
            return accepted.split(whereSeparator: \.isNewline).contains(Substring(hash))
        }
    }

    public func install(_ plan: RuntimePlan, onProgress: @escaping @Sendable (InstallProgress) -> Void) async throws {
        let flavor = try plan.imageFlavor()
        let version = try plan.androidVersion()
        try paths.prepareDirectories()
        let downloader = RuntimeDownload(root: paths.root)
        let cachedBytes = try plan.packages.reduce(Int64(0)) { try $0 + downloader.cachedByteCount(for: $1.archive) }
        let requiredSpace = max(0, Int64(flavor.minimumFreeGB) * 1024 * 1024 * 1024 - cachedBytes)
        let capacity = try paths.root.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        if let available = capacity.volumeAvailableCapacityForImportantUsage, available < requiredSpace {
            throw MandroidError.message("At least \(flavor.minimumFreeGB) GB of free space is required to install \(flavor.title) and create a device.")
        }
        let staging = paths.root.appendingPathComponent(".staging/runtime-\(UUID().uuidString)")
        try FileTransaction.validate(staging.appendingPathComponent("entry"), inside: paths.root)
        try FileManager.default.createDirectory(at: staging, withIntermediateDirectories: true)
        var keepRecoveryFiles = false
        defer { if !keepRecoveryFiles { try? FileManager.default.removeItem(at: staging) } }
        let newSDK = staging.appendingPathComponent("sdk")
        try FileManager.default.createDirectory(at: newSDK, withIntermediateDirectories: true)
        var components: [String] = []
        var reusedTools: Set<String> = []
        let receipts = RuntimeKey.all.compactMap { key in
            (try? Data(contentsOf: paths.installationReceipt(for: key.flavor, version: key.version)))
                .flatMap { try? JSONDecoder().decode(RuntimeReceipt.self, from: $0) }
        }.sorted { $0.acceptedAt > $1.acceptedAt }
        var completedBytes: Int64 = 0
        for (index, package) in plan.packages.enumerated() {
            try Task.checkCancellation()
            let base = Double(completedBytes) / Double(plan.downloadSize)
            let step = Double(package.archive.size) / Double(plan.downloadSize)
            if ["emulator", "platform-tools"].contains(package.id),
               let installed = receipts.lazy.compactMap({ $0.plan.packages.first { $0.id == package.id } }).first,
               installed.revision == package.revision, installed.archive == package.archive,
               FileManager.default.isExecutableFile(atPath: (package.id == "emulator" ? paths.emulator : paths.adb).path) {
                reusedTools.insert(package.id)
                onProgress(InstallProgress(message: "Reusing installed \(package.name)…", fraction: base + step))
                completedBytes += package.archive.size
                continue
            }
            let zip = try await downloader.fetch(package.archive) { progress in
                let received = ByteCountFormatter.string(fromByteCount: progress.receivedBytes, countStyle: .file)
                let total = ByteCountFormatter.string(fromByteCount: progress.totalBytes, countStyle: .file)
                let label: String
                if let attempt = progress.retryAttempt { label = "Download interrupted. Retrying \(package.name) (\(attempt)/3)…" }
                else { label = "Downloading \(package.name) \(package.revision) · \(received) / \(total)" }
                let fraction = Double(progress.receivedBytes) / Double(progress.totalBytes)
                onProgress(InstallProgress(message: label, fraction: base + fraction * step * 0.85))
            }
            onProgress(InstallProgress(message: "Verifying and extracting \(package.name)…", fraction: base + step * 0.85))
            let extracted = staging.appendingPathComponent("unpacked-\(index)")
            try await Self.extractArchive(zip, to: extracted)
            let source: URL; let destination: URL
            switch package.id {
            case "emulator", "platform-tools":
                source = extracted.appendingPathComponent(package.id)
                destination = newSDK.appendingPathComponent(package.id)
                components.append(package.id)
            default:
                let abi = HostArchitecture.current.androidABI
                guard package.id == flavor.packageID(version: version) else {
                    throw MandroidError.message("Unsupported runtime package.")
                }
                source = extracted.appendingPathComponent(abi)
                let relative = "system-images/android-\(version.rawValue)/\(flavor.rawValue)/\(abi)"
                destination = newSDK.appendingPathComponent(relative)
                components.append(relative)
            }
            try FileManager.default.createDirectory(at: destination.deletingLastPathComponent(), withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: source, to: destination)
            completedBytes += package.archive.size
        }
        try Task.checkCancellation()
        let fm = FileManager.default
        guard fm.isExecutableFile(atPath: (reusedTools.contains("emulator") ? paths.emulator : newSDK.appendingPathComponent("emulator/emulator")).path),
              fm.isExecutableFile(atPath: (reusedTools.contains("platform-tools") ? paths.adb : newSDK.appendingPathComponent("platform-tools/adb")).path),
              fm.fileExists(atPath: newSDK.appendingPathComponent("system-images/android-\(version.rawValue)/\(flavor.rawValue)/\(HostArchitecture.current.androidABI)/system.img").path) else {
            throw MandroidError.message("The downloaded runtime is missing required files.")
        }
        let licensesDirectory = newSDK.appendingPathComponent("licenses")
        try fm.createDirectory(at: licensesDirectory, withIntermediateDirectories: true)
        for license in plan.licenses {
            guard !license.id.isEmpty, license.id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else {
                throw MandroidError.message("Invalid SDK license name.")
            }
            // This receipt is written only after the user accepts the displayed terms.
            let hash = Insecure.SHA1.hash(data: Data(license.text.utf8)).map { String(format: "%02x", $0) }.joined()
            var accepted = (try? String(contentsOf: paths.sdk.appendingPathComponent("licenses/\(license.id)"), encoding: .utf8)) ?? ""
            if !accepted.split(whereSeparator: \.isNewline).contains(Substring(hash)) { accepted += "\n" + hash + "\n" }
            try accepted.write(to: licensesDirectory.appendingPathComponent(license.id), atomically: true, encoding: .utf8)
            components.append("licenses/\(license.id)")
        }
        try Task.checkCancellation()
        let receipt = RuntimeReceipt(plan: plan, acceptedAt: Date())
        do {
            try RuntimeCommitter.commit(stagedSDK: newSDK, sdk: paths.sdk, components: components,
                                        receipt: JSONEncoder().encode(receipt), receiptURL: paths.installationReceipt(for: flavor, version: version),
                                        dataRoot: paths.root)
        } catch let error as RuntimeRecoveryError {
            keepRecoveryFiles = true; throw error
        }
        for package in plan.packages { try? downloader.discard(package.archive) }
        onProgress(InstallProgress(message: "The \(flavor.title) runtime is ready.", fraction: 1))
    }

    static func extractArchive(_ archive: URL, to destination: URL) async throws {
        let listing = try await CommandRunner.run(URL(fileURLWithPath: "/usr/bin/unzip"), ["-Z1", archive.path], timeout: 60)
        guard listing.output.split(whereSeparator: \.isNewline).allSatisfy({ name in
            !name.hasPrefix("/") && !name.split(separator: "/").contains("..")
        }) else { throw MandroidError.message("The Android archive contains an invalid path.") }
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        // Some official SDK archives contain streaming ZIP64 entries >4 GiB
        // that ditto rejects. Use the same ZIP reader as the validated listing.
        _ = try await CommandRunner.run(URL(fileURLWithPath: "/usr/bin/unzip"),
                                       ["-q", archive.path, "-d", destination.path], timeout: 300)
    }

    public static func verify(_ file: URL, archive: SDKArchive) throws {
        let size = try FileManager.default.attributesOfItem(atPath: file.path)[.size] as? NSNumber
        guard size?.int64Value == archive.size else { throw MandroidError.message("The download is incomplete. Please try again.") }
        let handle = try FileHandle(forReadingFrom: file); defer { try? handle.close() }
        var sha1 = Insecure.SHA1(); var sha256 = SHA256()
        while let chunk = try handle.read(upToCount: 1_048_576), !chunk.isEmpty {
            try Task.checkCancellation()
            if archive.checksumType == "sha1" { sha1.update(data: chunk) } else { sha256.update(data: chunk) }
        }
        let hash: String
        switch archive.checksumType {
        case "sha1": hash = sha1.finalize().map { String(format: "%02x", $0) }.joined()
        case "sha256": hash = sha256.finalize().map { String(format: "%02x", $0) }.joined()
        default: throw MandroidError.message("Unsupported checksum type.")
        }
        guard hash == archive.checksum else { throw MandroidError.message("The download checksum does not match. Download the runtime again.") }
    }
}
