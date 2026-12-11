import Darwin
import Foundation
import Observation

public enum SessionState: String, Sendable {
    case stopped, starting, running, stopping
    public var label: String {
        switch self {
        case .stopped: "Stopped"
        case .starting: "Starting"
        case .running: "Running"
        case .stopping: "Stopping"
        }
    }
}

@MainActor @Observable
public final class EmulatorSession {
    public private(set) var state: SessionState = .stopped
    public private(set) var profileID: UUID?
    public private(set) var serial: String?
    public private(set) var rootActive: Bool?
    public private(set) var rootBusy = false
    public private(set) var googleServicesReady = false
    public private(set) var magiskAvailable = false
    public private(set) var systemWritable = false
    public private(set) var log = ""
    public private(set) var logURL: URL?
    private let paths: RuntimePaths
    private var process: Process?
    private var portLease: EmulatorPortLease?
    private var logHandle: FileHandle?
    private var monitor: Task<Void, Never>?
    private var connectionVerified = false
    private var activeFlavor: SystemImageFlavor?
    private var activeVersion: AndroidVersion?
    private var activeMagisk = false
    private var magiskBinary: String?
    private var allowsSystemWrite = false
    private var api32ZygiskRestartRequired = false
    public init(paths: RuntimePaths) { self.paths = paths }

    public func appendLog(_ message: String) {
        let time = Date().formatted(date: .omitted, time: .standard)
        log += "[\(time)] \(message)\n"
        if log.count > 30_000 { log = String(log.suffix(25_000)) }
    }

    public func start(_ profile: DeviceProfile, headless: Bool = true, muteAudio: Bool = false) async throws {
        _ = try profile.validated()
        guard state == .stopped, paths.isInstalled(for: profile.imageFlavor, version: profile.androidVersion) else {
            throw MandroidError.message("Install the runtime and stop the running device first.")
        }
        state = .starting; profileID = profile.id; rootActive = nil
        activeFlavor = profile.imageFlavor; activeVersion = profile.androidVersion; googleServicesReady = false
        activeMagisk = profile.magiskEnabled; magiskAvailable = false
        allowsSystemWrite = profile.writableSystem; systemWritable = false
        do {
            if profile.magiskEnabled { _ = try MagiskInstallation.validate(paths: paths, profile: profile) }
            try AVDConfiguration.write(profile, paths: paths)
            let acceleration = try await CommandRunner.run(paths.emulator, ["-accel-check"], environment: paths.environment, timeout: 15)
            appendLog(acceleration.output.trimmingCharacters(in: .whitespacesAndNewlines))
            let lease = try EmulatorPortLease.acquire()
            portLease = lease
            let port = lease.port
            serial = "emulator-\(port)"
            let rawLog = paths.logs.appendingPathComponent("\(profile.avdName)-\(UUID().uuidString.prefix(8)).log")
            FileManager.default.createFile(atPath: rawLog.path, contents: nil)
            let handle = try FileHandle(forWritingTo: rawLog)
            logHandle = handle; logURL = rawLog
            let child = Process()
            child.executableURL = paths.emulator
            child.arguments = AVDConfiguration.launchArguments(profile, port: port, headless: headless,
                                                               magiskRamdisk: MagiskInstallation.ramdisk(paths: paths, profile: profile), muteAudio: muteAudio)
            child.environment = paths.environment
            child.standardOutput = handle; child.standardError = handle
            child.standardInput = FileHandle.nullDevice
            try child.run(); process = child
            appendLog("Starting \(profile.name) · \(serial ?? "") · \(profile.memoryMB) MB RAM")
            let deadline = Date().addingTimeInterval(240)
            var booted = false
            while Date() < deadline {
                try Task.checkCancellation()
                guard child.isRunning, state == .starting else {
                    throw MandroidError.message("Android Emulator has stopped. Open the emulator log for details.")
                }
                if let result = try? await adb(["shell", "getprop", "sys.boot_completed"], timeout: 5),
                   result.output.trimmingCharacters(in: .whitespacesAndNewlines) == "1" {
                    booted = true; break
                }
                try await Task.sleep(for: .seconds(2))
            }
            guard booted else { throw MandroidError.message("Android did not finish booting within 4 minutes. Check the emulator log.") }
            let identity = try await adb(["emu", "avd", "name"], timeout: 5)
            guard identity.output.split(whereSeparator: \.isNewline).first.map(String.init) == profile.avdName else {
                throw MandroidError.message("The ADB device does not match the device just started.")
            }
            connectionVerified = true
            if profile.imageFlavor.supportsRoot {
                // AOSP can boot with adbd already rooted. Always enforce the selected mode.
                try await applyRoot(profile.rootEnabled)
            } else {
                // Production Play images reject root/unroot commands. Verify the normal shell directly.
                let uid = try await adb(["shell", "id", "-u"])
                guard RootVerification.matches(uid.output, enabled: false) else {
                    throw MandroidError.message("Unable to verify the standard shell on the Google Play image.")
                }
                rootActive = false
                if profile.magiskEnabled {
                    let release = MagiskRelease.compatible(with: profile.androidVersion)
                    for candidate in ["/debug_ramdisk/magisk", "/sbin/magisk", "/system/bin/magisk", "/system/xbin/magisk"] {
                        if let version = try? await adb(["shell", candidate, "-V"], timeout: 5),
                           version.output.trimmingCharacters(in: .whitespacesAndNewlines) == release.versionCode {
                            magiskBinary = candidate; break
                        }
                    }
                    guard magiskBinary != nil else {
                        throw MandroidError.message("Android has booted, but Magisk \(release.version) could not be verified. Disable Magisk to use the original ramdisk.")
                    }
                    // The first patched boot can remove the preinstalled manager while replacing its stub.
                    // Restore only the pinned official APK if Package Manager cannot find it.
                    if let manager = try? await adb(["shell", "pm", "path", "com.topjohnwu.magisk"]),
                       GoogleServicesVerification.isInstalled(manager.output) {
                        // Manager is already installed; preserve its settings and grants.
                    } else {
                        let apk = paths.root.appendingPathComponent("tools/Magisk-v\(release.version).apk")
                        try RuntimeInstaller.verify(apk, archive: release.archive)
                        let installed = try await adb(["install", "-r", apk.path], timeout: 90)
                        guard installed.output.split(whereSeparator: \.isNewline).contains("Success") else {
                            throw MandroidError.message("Unable to install the Magisk manager app: \(installed.output)")
                        }
                        appendLog("Restored the official Magisk manager app after boot.")
                    }
                    magiskAvailable = true
                    rootActive = nil
                    appendLog("Magisk \(release.version) is ready. Select Verify Root to grant su access to ADB shell.")
                }
                for package in GoogleServicesVerification.packages {
                    let result = try await adb(["shell", "pm", "path", package])
                    guard GoogleServicesVerification.isInstalled(result.output) else {
                        throw MandroidError.message("The Google Play image is missing package \(package). Check the runtime.")
                    }
                }
                googleServicesReady = true
                appendLog("Verified Google Play Store, Google Play Services, and Google Services Framework.")
            }
            guard child.isRunning else { throw MandroidError.message("The emulator stopped during boot.") }
            state = .running
            appendLog("Android is ready. \(activeMagisk ? "Magisk su: verify UID 0." : "ADB root: \(rootActive == true ? "enabled" : "disabled").")")
            monitor = Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    guard let self, !Task.isCancelled else { return }
                    if self.process?.isRunning != true {
                        self.appendLog("The Android process has stopped.")
                        self.finish(); return
                    }
                }
            }
        } catch {
            // Cleanup must finish even when the boot task itself was cancelled.
            await Task { await self.stop() }.value
            throw error
        }
    }

    public func stop() async {
        guard state != .stopped, state != .stopping else { return }
        state = .stopping; monitor?.cancel(); monitor = nil
        if connectionVerified {
            _ = try? await adb(["shell", "sync"], timeout: 5)
        }
        // Only signal the Process launched by this instance; never kill other emulators.
        if let child = process, child.isRunning {
            if connectionVerified {
                _ = try? await adb(["emu", "kill"], timeout: 5)
            } else {
                child.terminate()
            }
            let deadline = Date().addingTimeInterval(8)
            while child.isRunning && Date() < deadline {
                try? await Task.sleep(for: .milliseconds(200))
            }
            if child.isRunning { child.terminate() }
            let grace = Date().addingTimeInterval(2)
            while child.isRunning && Date() < grace {
                try? await Task.sleep(for: .milliseconds(100))
            }
            if child.isRunning { kill(child.processIdentifier, SIGKILL) }
        }
        appendLog("Device stopped.")
        finish()
    }

    public func setRoot(_ enabled: Bool) async throws {
        guard state == .running, !rootBusy else { throw MandroidError.message("The device is not ready.") }
        guard activeFlavor?.supportsRoot == true else {
            throw MandroidError.message("Official Google Play images do not support ADB root. Use an AOSP device for ADB root.")
        }
        try await applyRoot(enabled)
    }

    public func installMagisk(for profile: DeviceProfile) async throws {
        guard state == .running, profileID == profile.id, connectionVerified, !activeMagisk,
              profile.imageFlavor == .googlePlay, let serial else {
            throw MandroidError.message("Start the selected Google Play device with Magisk disabled before installing.")
        }
        let session = self
        try await MagiskInstaller(paths: paths).install(profile: profile, serial: serial) { [weak session] message in
            Task { @MainActor [weak session] in session?.appendLog(message.trimmingCharacters(in: .whitespacesAndNewlines)) }
        }
    }

    public func verifyMagiskRoot() async throws {
        guard state == .running, magiskAvailable, let magiskBinary, !rootBusy else {
            throw MandroidError.message("Start the Google Play device with Magisk first.")
        }
        rootBusy = true; rootActive = nil
        defer { rootBusy = false }
        appendLog("Requesting su access for ADB shell. Select Grant in Magisk on Android if prompted.")
        let result: CommandResult
        do {
            result = try await adb(["shell", ShellQuoting.quote(magiskBinary) + " su -c " + ShellQuoting.quote("id -u")], timeout: 45)
        } catch is CancellationError { throw CancellationError() }
        catch {
            throw MandroidError.message("ADB Shell has not been granted su access. Open Magisk, grant Shell access, and verify again.\n\(error.localizedDescription)")
        }
        guard RootVerification.matches(result.output, enabled: true) else {
            throw MandroidError.message("ADB shell has no su access. Grant access in Magisk, then verify again.")
        }
        rootActive = true
        appendLog("Verified Magisk through ADB su: UID 0. The adbd process still uses UID 2000.")
    }

    public func openMagisk() async throws {
        guard state == .running, activeFlavor == .googlePlay else { return }
        try await AndroidPackageLauncher.open("com.topjohnwu.magisk") { arguments in
            try await self.adb(arguments, timeout: 10).output
        }
        appendLog("Opened the Magisk app.")
    }

    public func verifyFridaCompatibility() async throws {
        guard FridaAPI32Compatibility.applies(flavor: activeFlavor, version: activeVersion, magisk: activeMagisk) else { return }
        guard let magiskBinary else { throw MandroidError.message("Magisk has not been verified.") }
        let result = try await runAsRoot(FridaAPI32Compatibility.query(binary: magiskBinary))
        guard try FridaAPI32Compatibility.setting(from: result.output) == .disabled, !api32ZygiskRestartRequired else {
            throw MandroidError.message("Google Play API 32: select Disable Zygisk and Reboot before running Frida. The default Zygisk configuration can cause ART crashes when spawning processes.")
        }
    }

    /// Called only by the explicit compatibility action. The caller must cold-restart this VM.
    public func disableZygiskForFridaAPI32() async throws {
        guard FridaAPI32Compatibility.applies(flavor: activeFlavor, version: activeVersion, magisk: activeMagisk),
              let magiskBinary else { throw MandroidError.message("This option only applies to Google Play API 32 with Magisk.") }
        // ADB can lose the reply after SQL committed. Keep the restart gate set
        // even when the command or its verification fails.
        api32ZygiskRestartRequired = true
        let result = try await runAsRoot(FridaAPI32Compatibility.disable(binary: magiskBinary))
        guard try FridaAPI32Compatibility.setting(from: result.output) == .disabled else {
            throw MandroidError.message("Unable to verify that Zygisk is disabled.")
        }
        appendLog("Disabled Zygisk for Frida API 32. A cold boot is required to apply the change.")
    }

    public func runAsRoot(_ command: String, timeout: TimeInterval = 30, mountMaster: Bool = false) async throws -> CommandResult {
        guard state == .running, connectionVerified, rootActive == true else {
            throw MandroidError.message("Enable and verify root (UID 0) before running administrator commands.")
        }
        if activeMagisk, let magiskBinary {
            let options = mountMaster ? " su -M -c " : " su -c "
            return try await adb(["shell", ShellQuoting.quote(magiskBinary) + options + ShellQuoting.quote(command)], timeout: timeout)
        }
        return try await adb(["shell", command], timeout: timeout)
    }

    private func applyRoot(_ enabled: Bool) async throws {
        rootBusy = true; rootActive = nil
        defer { rootBusy = false }
        let deadline = Date().addingTimeInterval(25)
        var requested = false
        while Date() < deadline {
            try Task.checkCancellation()
            guard process?.isRunning == true else { throw MandroidError.message("The device has stopped.") }
            // Check first: a previous request may have restarted adbd even when
            // its reply was lost. Never report success until the UID is verified.
            if let result = try? await adb(["shell", "id", "-u"], timeout: 4),
               RootVerification.matches(result.output, enabled: enabled) {
                rootActive = enabled
                appendLog(enabled ? "Verified ADB UID 0 (root)." : "Verified ADB UID 2000 (shell).")
                return
            }
            if !requested {
                do {
                    let result = try await adb([enabled ? "root" : "unroot"], timeout: 5)
                    appendLog(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
                    requested = true
                } catch is CancellationError { throw CancellationError() }
                catch {
                    let message = error.localizedDescription.lowercased()
                    let reconnecting = ["closed", "device offline", "no devices/emulators found", "connection reset"]
                        .contains { message.contains($0) } || (message.contains("device") && message.contains("not found"))
                    guard reconnecting else { throw error }
                }
            }
            try await Task.sleep(for: .milliseconds(500))
        }
        throw MandroidError.message("Unable to verify ADB privileges. The Android image must support adb root. The current privilege state is unknown.")
    }

    public func installAPK(_ file: URL) async throws {
        guard state == .running, !rootBusy else { throw MandroidError.message("Wait for the device to be ready.") }
        guard file.pathExtension.lowercased() == "apk", FileManager.default.fileExists(atPath: file.path) else {
            throw MandroidError.message("Select an .apk file.")
        }
        appendLog("Installing \(file.lastPathComponent)…")
        let result = try await adb(["install", "-r", file.path], timeout: 180)
        guard result.output.split(whereSeparator: \.isNewline).contains("Success") else {
            throw MandroidError.message(result.output)
        }
        appendLog("Installed \(file.lastPathComponent). Open the app from the Android display.")
    }

    public func key(_ code: Int) async throws {
        guard state == .running else { return }
        _ = try await adb(["shell", "input", "keyevent", String(code)])
    }

    public func openPlayStore() async throws {
        guard state == .running, googleServicesReady else { throw MandroidError.message("The Google Play device is not ready.") }
        let result = try await adb(["shell", "am", "start", "-a", "android.intent.action.MAIN", "-c", "android.intent.category.LAUNCHER", "-p", "com.android.vending"])
        guard !result.output.contains("Error:") else { throw MandroidError.message(result.output) }
        appendLog("Opened Google Play Store. Sign in to your Google account in the Android window.")
    }

    public func rotateScreen() async throws {
        guard state == .running else { return }
        let previous = try await adb(["shell", "wm", "user-rotation"])
        let policy = previous.output.trimmingCharacters(in: .whitespacesAndNewlines)
        let wasFree = policy == "free"
        let original = UserRotation.lockedValue(policy)
        guard wasFree || original != nil else { throw MandroidError.message("Unable to read the Android rotation mode: \(policy)") }
        do {
            // Freeze the actual display angle before reading it, including when
            // auto-rotate was enabled. Sensor rotation alone cannot rotate a locked device.
            _ = try await adb(["shell", "wm", "user-rotation", "lock"])
            let frozen = try await adb(["shell", "wm", "user-rotation"])
            guard let current = UserRotation.lockedValue(frozen.output) else { throw MandroidError.message("Unable to read the Android display orientation.") }
            let sensors = try await adb(["emu", "rotate"], timeout: 10)
            guard !sensors.output.contains("KO:") else { throw MandroidError.message(sensors.output) }
            _ = try await adb(["shell", "wm", "user-rotation", "lock", String((current & 1) ^ 1)])
            if wasFree { _ = try await adb(["shell", "wm", "user-rotation", "free"]) }
        } catch {
            if wasFree { _ = try? await adb(["shell", "wm", "user-rotation", "free"]) }
            else if let original { _ = try? await adb(["shell", "wm", "user-rotation", "lock", String(original)]) }
            throw error
        }
    }

    public func remountSystem() async throws -> String {
        guard state == .running, allowsSystemWrite, rootActive == true else {
            throw MandroidError.message("Enable Writable /system before booting and verify root (UID 0).")
        }
        let plan = SystemWritePlan()
        do {
            let result = try await runAsRoot(plan.setupScript, timeout: 90, mountMaster: true)
            appendLog(result.output.trimmingCharacters(in: .whitespacesAndNewlines))
            guard result.output.split(whereSeparator: \.isNewline).contains("MANDROID_SYSTEM_OVERLAY_READY") else {
                throw MandroidError.message("No /system mount confirmation was received.")
            }
            // Verify from ordinary ADB too: a successful mount in su's isolated
            // namespace alone is not enough to make the system globally writable.
            let read = try await adb(["shell", "cat", plan.probe], timeout: 10)
            guard read.output.trimmingCharacters(in: .whitespacesAndNewlines) == plan.token else {
                throw MandroidError.message("The write layer is not present in the ADB mount namespace.")
            }
            _ = try await runAsRoot(plan.cleanupProbe, timeout: 10, mountMaster: true)
            systemWritable = true
            let message = "/system is writable · Private 512 MB OverlayFS · Changes stored in device data."
            appendLog(message)
            return message
        } catch {
            _ = await Task { try? await self.runAsRoot(plan.cleanupProbe, timeout: 5, mountMaster: true) }.value
            systemWritable = false
            appendLog("Unable to enable writable /system: \(error.localizedDescription)")
            throw error
        }
    }

    /// Returns true when the guest needs a reboot to mount /system before ART
    /// and zygote load their executables. AOSP does not use a Magisk boot hook.
    public func prepareSystemWriteBoot() async throws -> Bool {
        guard activeMagisk else { return false }
        if !allowsSystemWrite {
            guard try await hasManagedSystemOverlay() else { return false }
            _ = try await runAsRoot(SystemWriteBootPlan().disableScript, mountMaster: true)
            return true
        }
        let environment = try await runAsRoot("if [ -x /data/adb/magisk/busybox ]; then echo MANDROID_MAGISK_ENV_READY; fi", mountMaster: true)
        guard environment.output.split(whereSeparator: \.isNewline).contains("MANDROID_MAGISK_ENV_READY") else {
            throw MandroidError.message("Magisk has not completed additional setup. Open Magisk, select OK in “Requires Additional Setup”, wait for Android to reboot, then reconnect and try writable /system again.")
        }
        let result = try await runAsRoot(SystemWriteBootPlan().installScript, timeout: 30, mountMaster: true)
        let changed = result.output.split(whereSeparator: \.isNewline).contains("MANDROID_BOOT_INSTALLED")
        guard changed || result.output.split(whereSeparator: \.isNewline).contains("MANDROID_BOOT_UNCHANGED") else {
            throw MandroidError.message("Unable to verify the writable /system boot script.")
        }
        let boot = try await runAsRoot("cat /proc/sys/kernel/random/boot_id; cat " + ShellQuoting.quote(SystemWriteBootPlan.bootIDPath) + " 2>/dev/null || true", mountMaster: true)
        let ids = boot.output.split(whereSeparator: \.isNewline)
        return changed || ids.count != 2 || ids[0] != ids[1]
    }

    public func hasManagedSystemOverlay() async throws -> Bool {
        let result = try await adb(["shell", "cat", "/proc/mounts"])
        return result.output.split(whereSeparator: \.isNewline).contains { row in
            let fields = row.split(whereSeparator: \.isWhitespace)
            return fields.count > 2 && fields[0] == SystemWritePlan.source && fields[1] == "/system" && fields[2] == "overlay"
        }
    }

    public func screenshot(to file: URL) async throws {
        guard state == .running else { throw MandroidError.message("The device is not ready.") }
        let remote = "/sdcard/mandroide-\(UUID().uuidString).png"
        do {
            _ = try await adb(["shell", "screencap", "-p", remote])
            _ = try await adb(["pull", remote, file.path])
            _ = try? await adb(["shell", "rm", remote])
        } catch {
            _ = try? await adb(["shell", "rm", remote])
            throw MandroidError.message("Unable to capture the Android screen.\n\(error.localizedDescription)")
        }
        appendLog("Screenshot saved: \(file.lastPathComponent)")
    }

    public func shellScript(root: Bool = false) throws -> URL {
        guard state == .running, let serial, let profileID else { throw MandroidError.message("The device is not ready.") }
        guard !root || (magiskAvailable && rootActive == true) else { throw MandroidError.message("Verify Magisk root first.") }
        let prefix = "mandroide_" + profileID.uuidString.lowercased().replacingOccurrences(of: "-", with: "")
        let file = paths.logs.appendingPathComponent(prefix + (root ? "-root-shell.command" : "-shell.command"))
        let rootArguments = root ? " \(magiskBinary ?? "/debug_ramdisk/magisk") su" : ""
        let script = "#!/bin/zsh\nexec \(ShellQuoting.quote(paths.adb.path)) -s \(ShellQuoting.quote(serial)) shell\(rootArguments)\n"
        try script.write(to: file, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        return file
    }

    private func adb(_ arguments: [String], timeout: TimeInterval = 30) async throws -> CommandResult {
        guard let serial else { throw MandroidError.message("No Android device is connected.") }
        return try await CommandRunner.run(paths.adb, ["-s", serial] + arguments, environment: paths.environment, timeout: timeout)
    }

    private func finish() {
        monitor?.cancel(); monitor = nil
        process = nil; try? logHandle?.close(); logHandle = nil
        portLease = nil
        serial = nil; profileID = nil; rootActive = nil; connectionVerified = false
        allowsSystemWrite = false; systemWritable = false
        activeFlavor = nil; activeVersion = nil; api32ZygiskRestartRequired = false
        activeMagisk = false; magiskAvailable = false; magiskBinary = nil; googleServicesReady = false; state = .stopped
    }

}

public enum GoogleServicesVerification {
    public static let packages = ["com.android.vending", "com.google.android.gms", "com.google.android.gsf"]
    public static func isInstalled(_ output: String) -> Bool {
        output.split(whereSeparator: \.isNewline).contains { $0.hasPrefix("package:/") && $0.hasSuffix(".apk") }
    }
}

public enum ShellQuoting {
    public static func quote(_ value: String) -> String { "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'" }
}
