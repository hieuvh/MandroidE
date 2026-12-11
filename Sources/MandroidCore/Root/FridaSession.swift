import CryptoKit
import Foundation
import Observation

public struct FridaArtifact: Sendable {
    private struct CachedReceipt: Codable {
        let version: String
        let abi: String
        let binarySHA256: String
        let archiveSHA256: String?
    }
    public let version: String
    public let architecture: HostArchitecture
    public let url: URL
    public let size: Int64
    public let sha256: String?

    public static func validVersion(_ value: String) -> Bool {
        value.range(of: #"^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$"#, options: .regularExpression) != nil
    }
    public static func resolve(version: String?, architecture: HostArchitecture = .current) async throws -> Self {
        if let version, !validVersion(version) { throw MandroidError.message("The Frida version must use a format such as 17.31.1.") }
        let endpoint = version.map { "tags/\($0)" } ?? "latest"
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/frida/frida/releases/\(endpoint)")!)
        request.setValue("MandroidE", forHTTPHeaderField: "User-Agent"); request.timeoutInterval = 30
        let (data, response) = try await URLSession.shared.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw MandroidError.message("The official Frida release was not found. Check the version and your GitHub connection.") }
        return try parse(data, requestedVersion: version, architecture: architecture)
    }
    static func parse(_ data: Data, requestedVersion: String?, architecture: HostArchitecture) throws -> Self {
        struct Release: Decodable {
            struct Asset: Decodable { let name: String; let size: Int64; let browser_download_url: URL; let digest: String? }
            let tag_name: String; let assets: [Asset]
        }
        let release = try JSONDecoder().decode(Release.self, from: data)
        let version = release.tag_name, abi = architecture == .arm64 ? "arm64" : "x86_64"
        let name = "frida-server-\(version)-android-\(abi).xz"
        guard validVersion(version), requestedVersion == nil || requestedVersion == version,
              let asset = release.assets.first(where: { $0.name == name }),
              (1...100_000_000).contains(asset.size),
              asset.browser_download_url.absoluteString == "https://github.com/frida/frida/releases/download/\(version)/\(name)" else {
            throw MandroidError.message("This Frida release has no Android server matching the required version or architecture.")
        }
        let digest: String?
        if let value = asset.digest {
            guard value.hasPrefix("sha256:"), value.count == 71, value.dropFirst(7).allSatisfy(\.isHexDigit) else {
                throw MandroidError.message("Invalid Frida checksum.")
            }
            digest = String(value.dropFirst(7)).lowercased()
        } else { digest = nil }
        return Self(version: version, architecture: architecture, url: asset.browser_download_url, size: asset.size, sha256: digest)
    }
    public static func validateELF(_ data: Data, architecture: HostArchitecture) throws {
        guard data.count >= 64, data.prefix(6) == Data([0x7f, 0x45, 0x4c, 0x46, 2, 1]),
              Int(data[18]) | Int(data[19]) << 8 == (architecture == .arm64 ? 183 : 62) else {
            throw MandroidError.message("frida-server is not a 64-bit ELF binary for the expected Android architecture.")
        }
    }

    /// A pinned version already verified on download does not need GitHub again.
    public static func verifiedCachedBinary(version: String, architecture: HostArchitecture = .current,
                                            paths: RuntimePaths) throws -> URL? {
        guard validVersion(version) else { throw MandroidError.message("The Frida version must use a format such as 16.7.19.") }
        let directory = paths.root.appendingPathComponent("tools/frida/\(version)/\(architecture.androidABI)")
        let file = directory.appendingPathComponent("frida-server")
        func validDigest(_ value: String) -> Bool { value.count == 64 && value.allSatisfy(\.isHexDigit) }
        guard let receipt = try? JSONDecoder().decode(CachedReceipt.self, from: Data(contentsOf: directory.appendingPathComponent("receipt.json"))),
              receipt.version == version, receipt.abi == architecture.androidABI,
              validDigest(receipt.binarySHA256), receipt.archiveSHA256.map(validDigest) ?? true,
              let attributes = try? FileManager.default.attributesOfItem(atPath: file.path),
              let size = attributes[.size] as? NSNumber, (64...268_435_456).contains(size.intValue),
              let data = try? Data(contentsOf: file, options: .mappedIfSafe),
              SHA256.hash(data: data).map({ String(format: "%02x", $0) }).joined() == receipt.binarySHA256.lowercased(),
              (try? validateELF(data, architecture: architecture)) != nil else { return nil }
        return file
    }

    public func cachedBinary(paths: RuntimePaths) async throws -> URL {
        let fm = FileManager.default
        let directory = paths.root.appendingPathComponent("tools/frida/\(version)/\(architecture.androidABI)")
        let file = directory.appendingPathComponent("frida-server"), receiptURL = directory.appendingPathComponent("receipt.json")
        if let receipt = try? JSONDecoder().decode(CachedReceipt.self, from: Data(contentsOf: receiptURL)),
           receipt.version == version, receipt.abi == architecture.androidABI, receipt.archiveSHA256 == sha256,
           receipt.binarySHA256 == MagiskInstallation.digest(file), let data = try? Data(contentsOf: file) {
            try Self.validateELF(data, architecture: architecture); return file
        }
        let (temporary, response) = try await URLSession.shared.download(from: url)
        defer { try? fm.removeItem(at: temporary) }
        guard (response as? HTTPURLResponse)?.statusCode == 200,
              (try fm.attributesOfItem(atPath: temporary.path)[.size] as? NSNumber)?.int64Value == size else {
            throw MandroidError.message("The Frida download is incomplete.")
        }
        if let sha256 {
            try RuntimeInstaller.verify(temporary, archive: SDKArchive(url: url, size: size, checksum: sha256, checksumType: "sha256"))
        }
        let compressed = try Data(contentsOf: temporary, options: .mappedIfSafe)
        let data = try await Task.detached { try CompressedData.decompress(compressed, format: .xz, limit: 268_435_456) }.value
        try Task.checkCancellation()
        try Self.validateELF(data, architecture: architecture)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        try data.write(to: file, options: .atomic)
        let hash = SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        try JSONEncoder().encode(CachedReceipt(version: version, abi: architecture.androidABI, binarySHA256: hash, archiveSHA256: sha256)).write(to: receiptURL, options: .atomic)
        return file
    }
    public static func hostVersion() async -> String? {
        let home = FileManager.default.homeDirectoryForCurrentUser
        let path = (ProcessInfo.processInfo.environment["PATH"] ?? "").split(separator: ":").map(String.init)
        var directories = path + ["/opt/homebrew/bin", "/usr/local/bin", home.appendingPathComponent(".local/bin").path]
        let python = home.appendingPathComponent("Library/Python")
        if let versions = try? FileManager.default.contentsOfDirectory(at: python, includingPropertiesForKeys: nil) {
            directories += versions.sorted { $0.lastPathComponent > $1.lastPathComponent }.map { $0.appendingPathComponent("bin").path }
        }
        var visited: Set<String> = []
        for directory in directories where !directory.isEmpty && visited.insert(directory).inserted {
            let file = URL(fileURLWithPath: directory).appendingPathComponent("frida")
            guard FileManager.default.isExecutableFile(atPath: file.path),
                  let result = try? await CommandRunner.run(file, ["--version"], timeout: 5) else { continue }
            let value = result.output.trimmingCharacters(in: .whitespacesAndNewlines)
            if validVersion(value) { return value }
        }
        return nil
    }
}

public enum FridaState: String, Sendable { case stopped, installing, running, failed }

@MainActor @Observable
public final class FridaSession {
    public private(set) var state: FridaState = .stopped
    public private(set) var version: String?
    public private(set) var port: String?
    public private(set) var lastError: String?
    public private(set) var status = "Not Running"
    private let paths: RuntimePaths
    private weak var emulator: EmulatorSession?
    private var serial: String?
    private var remote: String?
    private var pid: Int?
    private var startTicks: String?
    private var daemonStarted = false
    private var monitor: Task<Void, Never>?
    private var generation = UUID()
    public init(paths: RuntimePaths) { self.paths = paths }
    public var clientCommand: String? { port.map { "frida-ps -H 127.0.0.1:\($0)" } }

    public func start(version requested: String?, emulator: EmulatorSession) async throws {
        guard emulator.state == .running, emulator.rootActive == true, let serial = emulator.serial else {
            throw MandroidError.message("Enable and verify root (UID 0) before starting frida-server.")
        }
        try await emulator.verifyFridaCompatibility()
        try await stop()
        let token = UUID(); generation = token
        self.emulator = emulator; self.serial = serial; state = .installing; lastError = nil
        do {
            status = "Selecting Frida version…"
            let detected = requested == nil ? await FridaArtifact.hostVersion() : nil
            let pinned = requested ?? detected
            let selectedVersion: String
            let file: URL
            if let pinned, let cached = try FridaArtifact.verifiedCachedBinary(version: pinned, paths: paths) {
                selectedVersion = pinned; file = cached
                status = "Preparing frida-server \(pinned)…"
            } else {
                let artifact = try await FridaArtifact.resolve(version: pinned)
                selectedVersion = artifact.version
                status = "Downloading frida-server \(selectedVersion)…"
                file = try await artifact.cachedBinary(paths: paths)
            }
            version = selectedVersion
            try Task.checkCancellation()
            guard generation == token else { throw CancellationError() }
            let abi = try await adb(serial, ["shell", "getprop", "ro.product.cpu.abi"])
            guard abi.output.trimmingCharacters(in: .whitespacesAndNewlines) == HostArchitecture.current.androidABI else { throw MandroidError.message("The Frida architecture does not match the running Android device.") }
            let directory = "/data/local/tmp/mandroide-frida-" + UUID().uuidString.lowercased()
            remote = directory
            _ = try await adb(serial, ["shell", "mkdir", "-p", directory])
            _ = try await adb(serial, ["push", file.path, directory + "/frida-server"], timeout: 60)
            _ = try await adb(serial, ["shell", "chmod", "0755", directory + "/frida-server"])
            let reported = try await emulator.runAsRoot(ShellQuoting.quote(directory + "/frida-server") + " --version")
            guard reported.output.trimmingCharacters(in: .whitespacesAndNewlines) == selectedVersion else { throw MandroidError.message("The frida-server version in Android does not match the selected version.") }
            status = "Starting frida-server as root…"
            let q = ShellQuoting.quote
            // Frida's daemon handshake returns only after bind succeeds. Use a private
            // guest port so an existing manually started server remains independent.
            var guestPort: Int?
            for _ in 0..<3 {
                let candidate = Int.random(in: 32_000...58_000)
                do {
                    _ = try await emulator.runAsRoot("\(q(directory + "/frida-server")) -D -l 127.0.0.1:\(candidate) >\(q(directory + "/server.log")) 2>&1 </dev/null", timeout: 20)
                    daemonStarted = true
                    guestPort = candidate; break
                } catch {
                    try Task.checkCancellation()
                    let log = try? await emulator.runAsRoot("cat " + q(directory + "/server.log"))
                    if log?.output.localizedCaseInsensitiveContains("address already in use") != true {
                        throw MandroidError.message("frida-server could not open its port. \(log?.output ?? error.localizedDescription)")
                    }
                }
            }
            guard let guestPort else { throw MandroidError.message("Unable to find a private port for Frida in Android.") }
            let pidResult = try await emulator.runAsRoot("for p in $(pidof frida-server); do if [ \"$(readlink /proc/$p/exe)\" = \(q(directory + "/frida-server")) ]; then echo $p; fi; done")
            guard let pid = Int(pidResult.output.trimmingCharacters(in: .whitespacesAndNewlines)), pid > 1 else { throw MandroidError.message("Unable to identify the frida-server process.") }
            self.pid = pid
            _ = try await emulator.runAsRoot("echo \(pid) > " + q(directory + "/server.pid"))
            guard try await ownedProcessIsRunning() else {
                let log = try? await emulator.runAsRoot("cat " + q(directory + "/server.log"))
                throw MandroidError.message("frida-server failed to start. \(log?.output ?? "")")
            }
            let stat = try await adb(serial, ["shell", "cat", "/proc/\(pid)/stat"])
            guard let startTicks = Self.processStartTicks(stat.output, pid: pid) else { throw MandroidError.message("Unable to verify the Frida process lifetime.") }
            self.startTicks = startTicks
            let forward = try await adb(serial, ["forward", "tcp:0", "tcp:\(guestPort)"])
            let port = forward.output.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let number = UInt16(port), number > 0 else { throw MandroidError.message("Unable to forward the Frida port through ADB.") }
            self.port = port
            try Task.checkCancellation()
            guard generation == token else { throw CancellationError() }
            state = .running; status = "Running · UID 0 · \(selectedVersion)"
            emulator.appendLog("frida-server \(selectedVersion) · UID 0 · 127.0.0.1:\(port). The client version must match.")
            monitor = Task { [weak self] in
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: .seconds(3))
                        guard let self, self.generation == token else { return }
                        guard let serial = self.serial, let pid = self.pid else { return }
                        // No repeated su requests/toasts. Start time distinguishes PID reuse.
                        let stat = try await self.adb(serial, ["shell", "cat", "/proc/\(pid)/stat"], timeout: 5)
                        guard Self.processStartTicks(stat.output, pid: pid) == self.startTicks else {
                            throw MandroidError.message("frida-server has stopped in Android.")
                        }
                    } catch {
                        guard let self, self.generation == token, !Task.isCancelled else { return }
                        _ = await Task { try? await self.stop() }.value
                        self.state = .failed; self.lastError = error.localizedDescription; self.status = "Disconnected"; return
                    }
                }
            }
        } catch {
            let failure = error
            _ = await Task { try? await self.stop() }.value
            if !(failure is CancellationError) { state = .failed; lastError = failure.localizedDescription; status = "Failed to Start" }
            throw failure
        }
    }
    public func stop() async throws {
        generation = UUID(); monitor?.cancel(); monitor = nil
        let serial = self.serial, port = self.port, directory = remote, pid = self.pid
        var stopError: (any Error)?
        if emulator?.state == .running, daemonStarted, pid == nil {
            stopError = MandroidError.message("Unable to identify the Frida PID for a safe stop. Shut down the device to stop the server.")
        }
        if let emulator, emulator.state == .running, let directory, let pid {
            do {
                if try await ownedProcessIsRunning() {
                    let binary = ShellQuoting.quote(directory + "/frida-server")
                    _ = try await emulator.runAsRoot("if [ \"$(readlink /proc/\(pid)/exe)\" = \(binary) ]; then kill \(pid); fi", timeout: 5)
                    for _ in 0..<10 {
                        if (try? await ownedProcessIsRunning()) != true { break }
                        try await Task.sleep(for: .milliseconds(100))
                    }
                    if try await ownedProcessIsRunning() {
                        _ = try await emulator.runAsRoot("if [ \"$(readlink /proc/\(pid)/exe)\" = \(binary) ]; then kill -9 \(pid); fi", timeout: 5)
                    }
                }
            } catch { stopError = error }
        }
        if let serial, let port { _ = try? await adb(serial, ["forward", "--remove", "tcp:" + port], timeout: 4) }
        self.port = nil
        if stopError == nil {
            if let directory, let emulator, emulator.state == .running, emulator.rootActive == true {
                _ = try? await emulator.runAsRoot("rm -rf " + ShellQuoting.quote(directory), timeout: 5)
            } else if let serial, let directory { _ = try? await adb(serial, ["shell", "rm", "-rf", directory], timeout: 4) }
            self.serial = nil; remote = nil; self.pid = nil; startTicks = nil; daemonStarted = false; emulator = nil; state = .stopped; status = "Stopped"; lastError = nil
        } else {
            state = .failed; lastError = "Unable to stop Frida. Shut down the device to end the process."
            throw stopError!
        }
    }
    private func ownedProcessIsRunning() async throws -> Bool {
        guard let emulator, let pid, let directory = remote, emulator.state == .running else { return false }
        let result = try await emulator.runAsRoot("readlink /proc/\(pid)/exe 2>/dev/null; cat /proc/\(pid)/status 2>/dev/null; true", timeout: 5)
        let lines = result.output.split(whereSeparator: \.isNewline)
        return lines.first == Substring(directory + "/frida-server") && lines.contains { line in
            let fields = line.split(whereSeparator: \.isWhitespace)
            return fields.count >= 2 && fields[0] == "Uid:" && fields[1] == "0"
        }
    }
    nonisolated static func processStartTicks(_ stat: String, pid: Int) -> String? {
        // Field 2 (comm) may itself contain whitespace or ')'. Fields after it
        // start at field 3; starttime is field 22, offset 19 in that suffix.
        guard stat.hasPrefix("\(pid) ("), let close = stat.lastIndex(of: ")") else { return nil }
        let fields = stat[stat.index(after: close)...].split(whereSeparator: \.isWhitespace)
        guard fields.count > 19, UInt64(fields[19]) != nil, fields.first != "Z" else { return nil }
        return String(fields[19])
    }
    private func adb(_ serial: String, _ args: [String], timeout: TimeInterval = 30) async throws -> CommandResult {
        try await CommandRunner.run(paths.adb, ["-s", serial] + args, environment: paths.environment, timeout: timeout)
    }
}
