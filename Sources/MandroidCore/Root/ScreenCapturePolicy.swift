import Foundation
import Observation

/// A temporary policy for this app's rooted emulator. No system image is modified.
@MainActor @Observable
public final class ScreenCapturePolicy {
    public private(set) var isActive = false
    public private(set) var status = "FLAG_SECURE Not Applied"
    private let paths: RuntimePaths
    private weak var emulator: EmulatorSession?
    private var directory: String?
    private var pid: Int?
    private var startTicks: String?
    private var monitor: Task<Void, Never>?
    public init(paths: RuntimePaths) { self.paths = paths }

    public func start(emulator: EmulatorSession) async throws {
        guard emulator.state == .running, emulator.profileID != nil, let serial = emulator.serial else { return }
        if isActive, self.emulator === emulator { return }
        guard emulator.rootActive == true else {
            status = "FLAG_SECURE Enabled · Enable and Verify Root (UID 0)"
            return
        }
        await stop()
        self.emulator = emulator
        status = "Applying FLAG_SECURE settings…"
        do {
            let binary = try await Self.injector(paths: paths)
            try Task.checkCancellation()
            let abi = try await adb(serial, ["shell", "getprop", "ro.product.cpu.abi"])
            guard abi.output.trimmingCharacters(in: .whitespacesAndNewlines) == HostArchitecture.current.androidABI else {
                throw MandroidError.message("The display helper architecture does not match Android.")
            }
            let remote = "/data/local/tmp/mandroide-capture-" + UUID().uuidString.lowercased()
            directory = remote
            let script = paths.root.appendingPathComponent("tools/capture-policy.js")
            try Self.agent.write(to: script, atomically: true, encoding: .utf8)
            _ = try await adb(serial, ["shell", "mkdir", "-p", remote])
            _ = try await adb(serial, ["push", binary.path, remote + "/capture-inject"], timeout: 90)
            _ = try await adb(serial, ["push", script.path, remote + "/agent.js"])
            _ = try await adb(serial, ["shell", "chmod", "0755", remote + "/capture-inject"])
            let q = ShellQuoting.quote
            let launched = try await emulator.runAsRoot("\(q(remote + "/capture-inject")) -n system_server -s \(q(remote + "/agent.js")) >\(q(remote + "/agent.log")) 2>&1 </dev/null & echo $!", timeout: 15)
            guard let processID = Int(launched.output.trimmingCharacters(in: .whitespacesAndNewlines)), processID > 1 else {
                throw MandroidError.message("Unable to identify the FLAG_SECURE helper.")
            }
            pid = processID
            let stat = try await adb(serial, ["shell", "cat", "/proc/\(processID)/stat"])
            startTicks = FridaSession.processStartTicks(stat.output, pid: processID)
            guard startTicks != nil else { throw MandroidError.message("The FLAG_SECURE helper has stopped.") }
            var ready = false
            var output = ""
            for _ in 0..<40 {
                try Task.checkCancellation()
                output = (try await adb(serial, ["shell", "cat", remote + "/agent.log"])).output
                if output.contains("MANDROIDE_CAPTURE_READY") { ready = true; break }
                if output.contains("MANDROIDE_CAPTURE_ERROR") { break }
                try await Task.sleep(for: .milliseconds(250))
            }
            guard ready else { throw MandroidError.message("Unable to apply FLAG_SECURE settings: \(output.suffix(800))") }
            isActive = true; status = "FLAG_SECURE Disabled · This Device Session Only"
            emulator.appendLog(status)
            monitor = Task { [weak self] in
                while !Task.isCancelled {
                    do {
                        try await Task.sleep(for: .seconds(5))
                        guard let self, self.emulator?.state == .running, let pid = self.pid else { return }
                        let stat = try await self.adb(serial, ["shell", "cat", "/proc/\(pid)/stat"], timeout: 5)
                        guard FridaSession.processStartTicks(stat.output, pid: pid) == self.startTicks else {
                            throw MandroidError.message("The display helper has stopped. Reboot the device to apply it again.")
                        }
                    } catch {
                        guard !Task.isCancelled, let self else { return }
                        self.isActive = false; self.status = "FLAG_SECURE Unverified · \(error.localizedDescription)"
                        return
                    }
                }
            }
        } catch {
            await Task { await self.stop() }.value
            status = "FLAG_SECURE Not Applied · \(error.localizedDescription)"
            throw error
        }
    }

    public func stop() async {
        monitor?.cancel(); monitor = nil
        if let emulator, emulator.state == .running, emulator.rootActive == true,
           let directory, let pid, let startTicks, let serial = emulator.serial {
            // Check both executable and start time before signalling; never kill by name.
            let stat = try? await adb(serial, ["shell", "cat", "/proc/\(pid)/stat"], timeout: 4)
            if stat.flatMap({ FridaSession.processStartTicks($0.output, pid: pid) }) == startTicks {
                let q = ShellQuoting.quote
                _ = try? await emulator.runAsRoot("if [ \"$(readlink /proc/\(pid)/exe)\" = \(q(directory + "/capture-inject")) ]; then kill \(pid); fi", timeout: 5)
            }
            _ = try? await adb(serial, ["shell", "rm", "-rf", directory], timeout: 4)
        }
        emulator = nil; directory = nil; pid = nil; startTicks = nil
        isActive = false; status = "FLAG_SECURE Not Applied"
    }

    private func adb(_ serial: String, _ args: [String], timeout: TimeInterval = 30) async throws -> CommandResult {
        try await CommandRunner.run(paths.adb, ["-s", serial] + args, environment: paths.environment, timeout: timeout)
    }

    static func injector(paths: RuntimePaths, architecture: HostArchitecture = .current) async throws -> URL {
        let abi = architecture == .arm64 ? "arm64" : "x86_64"
        let name = "frida-inject-16.7.19-android-\(abi).xz"
        let url = URL(string: "https://github.com/frida/frida/releases/download/16.7.19/\(name)")!
        let hash = architecture == .arm64 ? "fba7b529de7c25915f308d40a51e13da843580e1f5f8e139d2e1cda2597fa637" : "5067656da28620d7016ff63b9149c75e9f08ffcc1fcf393d5adce9b4adf52026"
        let archive = SDKArchive(url: url, size: architecture == .arm64 ? 15_901_872 : 32_724_076, checksum: hash, checksumType: "sha256")
        let tools = paths.root.appendingPathComponent("tools/capture-policy-16.7.19/\(abi)")
        try FileManager.default.createDirectory(at: tools, withIntermediateDirectories: true)
        let cached = tools.appendingPathComponent(name)
        if (try? RuntimeInstaller.verify(cached, archive: archive)) == nil {
            let (temporary, response) = try await URLSession.shared.download(from: url)
            defer { try? FileManager.default.removeItem(at: temporary) }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw MandroidError.message("Unable to download the display helper from Frida.") }
            try RuntimeInstaller.verify(temporary, archive: archive)
            try Data(contentsOf: temporary).write(to: cached, options: .atomic)
        }
        let compressed = try Data(contentsOf: cached, options: .mappedIfSafe)
        let data = try await Task.detached { try CompressedData.decompress(compressed, format: .xz, limit: 268_435_456) }.value
        try Task.checkCancellation()
        try FridaArtifact.validateELF(data, architecture: architecture)
        let file = tools.appendingPathComponent("capture-inject")
        try data.write(to: file, options: .atomic)
        return file
    }

    // Clear only the caller's FLAG_SECURE bit while consulting the original
    // policy. Other restrictions (e.g. device policy) keep their original result.
    static let agent = #"""
    'use strict';
    Java.perform(function () {
      Java.scheduleOnMainThread(function () {
      try {
        const WindowState = Java.use('com.android.server.wm.WindowState');
        const original = WindowState.isSecureLocked.overload();
        function withoutSecureFlag(window, body) {
          const attrs = window.mAttrs.value;
          const flags = attrs.flags.value;
          if ((flags & 0x2000) === 0) return body();
          attrs.flags.value = flags & ~0x2000;
          try { return body(); }
          finally { attrs.flags.value = flags; }
        }
        original.implementation = function () {
          const self = this;
          return withoutSecureFlag(self, function () { return original.call(self); });
        };
        if (Java.use('android.os.Build$VERSION').SDK_INT.value <= 34) {
          // ART can inline isSecureLocked in Android 12–14's surface creation.
          // Mask only FLAG_SECURE around its caller; retain the original policy.
          const Animator = Java.use('com.android.server.wm.WindowStateAnimator');
          Animator.createSurfaceLocked.overloads.forEach(function (create) {
            create.implementation = function () {
              const self = this, args = Array.prototype.slice.call(arguments);
              return withoutSecureFlag(self.mWin.value, function () { return create.call(self, ...args); });
            };
          });
          const update = Animator.setSecureLocked.overload('boolean');
          update.implementation = function (enabled) {
            const self = this;
            return withoutSecureFlag(self.mWin.value, function () {
              return update.call(self, enabled && original.call(self.mWin.value));
            });
          };
        }
        console.log('MANDROIDE_CAPTURE_READY');
      } catch (error) {
        console.log('MANDROIDE_CAPTURE_ERROR: ' + error);
      }
      });
    });
    """#
}
