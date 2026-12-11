import Foundation
import MandroidCore

extension MandroidEProbe {
    /// Explicit opt-in journey: it refuses an unmarked root and never uses a default data root.
    @MainActor static func regression(root: URL, id: UUID, apk: URL, continueFridaFailure: Bool = false) async throws {
        let fm = FileManager.default
        let paths = RuntimePaths(root: root)
        guard try String(contentsOf: root.appendingPathComponent(".regression-root"), encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines) == "disposable",
              var profile = try ProfileStore(paths: paths).load().first(where: { $0.id == id }),
              profile.name.hasPrefix("Regression ") else {
            throw MandroidError.message("Regression requires a marked disposable root and its explicitly named test profile")
        }
        let lock = try RuntimeDataLock(paths: paths)
        defer { withExtendedLifetime(lock) {} }
        _ = try RuntimeRecovery.recover(paths: paths)
        let session = EmulatorSession(paths: paths)
        let display = AndroidDisplaySession(paths: paths)
        let frida = FridaSession(paths: paths)
        let policy = ScreenCapturePolicy(paths: paths)
        let reportURL = root.appendingPathComponent("regression-results.json")
        var checks: [[String: String]] = []
        var failures: [String] = []
        var clipboard: String?
        display.onClipboard = { clipboard = $0 }
        func record(_ name: String, _ evidence: String, passed: Bool = true) throws {
            checks.append(["name": name, "passed": String(passed), "evidence": evidence])
            try JSONSerialization.data(withJSONObject: ["passed": false, "checks": checks], options: [.prettyPrinted, .sortedKeys]).write(to: reportURL, options: .atomic)
            print("REGRESSION_CHECK", name, evidence); fflush(nil)
        }
        func adb(_ arguments: [String], timeout: TimeInterval = 30) async throws -> String {
            guard let serial = session.serial else { throw MandroidError.message("Regression session has no serial") }
            return try await CommandRunner.run(paths.adb, ["-s", serial] + arguments, environment: paths.environment, timeout: timeout).output.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        func wait(_ message: String, seconds: Double = 15, until predicate: @MainActor () async throws -> Bool) async throws {
            let deadline = Date().addingTimeInterval(seconds)
            while Date() < deadline {
                try Task.checkCancellation()
                if try await predicate() { return }
                try await Task.sleep(for: .milliseconds(200))
            }
            throw MandroidError.message(message)
        }
        func boot(_ value: DeviceProfile) async throws {
            try await session.start(value, headless: true, muteAudio: true)
            if session.magiskAvailable { try await session.verifyMagiskRoot() }
            if try await session.prepareSystemWriteBoot() {
                await session.stop()
                try await session.start(value, headless: true, muteAudio: true)
                if session.magiskAvailable { try await session.verifyMagiskRoot() }
                if try await session.prepareSystemWriteBoot() {
                    let diagnostic = try await session.runAsRoot("cat /data/adb/mandroide-system-rw/boot.log 2>/dev/null; ls -l /data/adb/post-fs-data.d; ls -l /data/adb/magisk; cat /proc/sys/kernel/random/boot_id; cat " + ShellQuoting.quote(SystemWriteBootPlan.bootIDPath) + " 2>/dev/null || true", mountMaster: true)
                    throw MandroidError.message("Regression early mount configuration did not settle after reboot: " + diagnostic.output)
                }
            }
            if value.writableSystem { _ = try await session.remountSystem() }
        }
        func stop() async {
            try? await frida.stop()
            await policy.stop()
            await display.stop()
            await session.stop()
        }
        func assertProof(_ value: String, expected: String, message: String) throws {
            guard value.trimmingCharacters(in: .whitespacesAndNewlines) == expected else { throw MandroidError.message(message + ": " + value) }
        }
        func launchField(_ text: String) async throws {
            _ = try await adb(["shell", "am", "start", "--activity-single-top", "-W", "-n", "app.mandroide.displayprobe/.MainActivity", "--es", "regressionText", ShellQuoting.quote(text)])
        }
        let token = UUID().uuidString.lowercased()
        let marker = "/data/local/tmp/mandroide-regression-marker"
        let systemMarker = "/system/etc/.mandroide-regression-" + token
        do {
            try await boot(profile)
            try record("boot-root", "API \(profile.androidVersion.rawValue), \(profile.imageFlavor.rawValue), root=\(session.rootActive == true)")
            guard session.rootActive == true else { throw MandroidError.message("Regression requires verified root") }
            let normalUID = try await adb(["shell", "id", "-u"])
            if profile.imageFlavor == .googlePlay {
                try assertProof(normalUID, expected: "2000", message: "Google Play adbd unexpectedly privileged")
                do { try await session.setRoot(true); throw MandroidError.message("Google Play accepted adb root") }
                catch let error as MandroidError {
                    guard error.localizedDescription.contains("do not support") else { throw error }
                }
                try record("google-play-root-boundary", "adbd UID 2000; Magisk su UID 0; adb-root request rejected")
            } else {
                try await session.setRoot(false)
                try assertProof(try await adb(["shell", "id", "-u"]), expected: "2000", message: "AOSP unroot failed")
                try await session.setRoot(true)
                try assertProof(try await adb(["shell", "id", "-u"]), expected: "0", message: "AOSP root failed")
                try record("aosp-root-unroot", "UID 0 → 2000 → 0")
            }
            _ = try await session.runAsRoot("printf '\(token)' > \(marker); sync")
            try await session.installAPK(apk)
            try record("apk-install", try await adb(["shell", "pm", "path", "app.mandroide.displayprobe"]))
            guard let serial = session.serial else { throw MandroidError.message("Missing regression serial") }
            try await display.start(serial: serial, deviceID: profile.id)
            try await wait("No video frames") { display.receivedFrames > 0 }
            try record("video", "\(display.dimensions.width)x\(display.dimensions.height); frames=\(display.receivedFrames)")
            try await policy.start(emulator: session)
            guard policy.isActive else { throw MandroidError.message("Capture policy did not activate") }
            try record("capture-policy", policy.status)
            try await launchField("seed")
            let paste = "Xin chào Android · regression \(token) 🧪"
            display.paste(paste)
            await display.flushInput()
            let encoded = Data(paste.utf8).base64EncodedString()
            try await wait("Unicode paste was not observed in the Android EditText") {
                let logs = try await adb(["logcat", "-d", "-v", "brief", "-s", "MandroidEDisplayProbe:I", "*:S"])
                return logs.contains("TEXT_BASE64=" + encoded)
            }
            try record("clipboard-to-android", paste)
            let copy = "Sao chép từ Android · \(token)"
            try await launchField(copy)
            clipboard = nil
            display.copy()
            try await wait("Android clipboard copy did not arrive") { clipboard == copy }
            try record("clipboard-from-android", clipboard ?? "")
            clipboard = nil
            display.copy(cut: true)
            try await wait("Android clipboard cut did not arrive") { clipboard == copy }
            let xml = try await adb(["shell", "uiautomator", "dump", "/data/local/tmp/mandroide-regression-ui.xml"])
            _ = xml
            let inputTree = try await adb(["shell", "cat", "/data/local/tmp/mandroide-regression-ui.xml"])
            guard !inputTree.contains(copy) else { throw MandroidError.message("Cut left the selected input text in Android") }
            try record("clipboard-cut", "Selected text removed; transport returned the same Unicode value")
            do { try await session.screenshot(to: root.appendingPathComponent("secure-display.png")) }
            catch {
                let diagnostic = try? await adb(["shell", "ls -ld /sdcard /data/local/tmp; screencap -p /data/local/tmp/mandroide-regression-diagnostic.png; echo SCREEN_STATUS:$?; ls -l /data/local/tmp/mandroide-regression-diagnostic.png"], timeout: 30)
                let displays = try? await adb(["shell", "screencap --help; dumpsys SurfaceFlinger --display-id"], timeout: 10)
                let privileged = try? await session.runAsRoot("screencap -p /data/local/tmp/mandroide-regression-root.png; echo ROOT_SCREEN_STATUS:$?; ls -l /data/local/tmp/mandroide-regression-root.png", timeout: 10)
                throw MandroidError.message("Regression screenshot failed: \(error.localizedDescription); \(diagnostic ?? "no diagnostic"); \(displays ?? "no display diagnostic"); \(privileged?.output ?? "no root diagnostic")")
            }
            try validateRegressionCapture(root.appendingPathComponent("secure-display.png"), report: root.appendingPathComponent("capture-pixels.json"))
            try record("secure-screenshot", "secure-display.png; fixture has FLAG_SECURE; fixture pixels verified")
            await stop()
            profile.writableSystem = true
            if profile.imageFlavor.supportsRoot { profile.rootEnabled = true }
            try ProfileStore(paths: paths).save([profile])
            try await boot(profile)
            _ = try await session.runAsRoot("printf '\(token)' > \(systemMarker); sync", mountMaster: true)
            try assertProof(try await adb(["shell", "cat", systemMarker]), expected: token, message: "System write was not visible outside su namespace")
            try record("system-write", "Marker visible from normal ADB; " + (try await adb(["shell", "getenforce"])))
            await stop()
            try await boot(profile)
            try assertProof(try await adb(["shell", "cat", systemMarker]), expected: token, message: "System overlay did not persist after reboot")
            _ = try await session.remountSystem()
            try record("system-reboot-idempotent", "Marker retained and repeated activation succeeded")
            let playAPI32 = FridaAPI32Compatibility.applies(flavor: profile.imageFlavor, version: profile.androidVersion, magisk: profile.magiskEnabled)
            if playAPI32 {
                try await session.disableZygiskForFridaAPI32()
                await stop()
                try await boot(profile)
                try await session.verifyFridaCompatibility()
                try assertProof(try await adb(["shell", "cat", marker]), expected: token, message: "Frida compatibility restart lost userdata")
                try assertProof(try await adb(["shell", "cat", systemMarker]), expected: token, message: "Frida compatibility restart lost system overlay")
                try record("frida-api32-compatibility", "Zygisk explicitly disabled; cold restart retained userdata and system marker")
            }
            guard let fridaSerial = session.serial else { throw MandroidError.message("Missing Frida serial") }
            let version = profile.androidVersion == .android12 ? "16.7.19" : "17.31.1"
            try await frida.start(version: version, emulator: session)
            guard let port = frida.port else { throw MandroidError.message("Frida has no forwarded port") }
            let ready = root.appendingPathComponent("regression-frida-ready.json")
            let result = root.appendingPathComponent("regression-frida-result.json")
            try JSONSerialization.data(withJSONObject: ["serial": fridaSerial, "port": port, "version": version, "api": profile.androidVersion.rawValue], options: .prettyPrinted).write(to: ready, options: .atomic)
            print("REGRESSION_FRIDA_READY", ready.path); fflush(nil)
            try await wait("Frida client journey did not finish", seconds: 360) { fm.fileExists(atPath: result.path) }
            let fridaResult = try JSONSerialization.jsonObject(with: Data(contentsOf: result)) as? [String: Any]
            if fridaResult?["passed"] as? Bool == true {
                try record("frida-java-spawn-attach-detach", "Client/server \(version), writable /system, fixture-only hooks")
            } else {
                guard continueFridaFailure else { throw MandroidError.message("Frida client journey failed; inspect regression-frida-result.json") }
                failures.append("frida-java-spawn-attach-detach")
                try record("frida-java-spawn-attach-detach", "FAILED: client/server \(version); see regression-frida-result.json. Continuing other explicitly disposable checks.", passed: false)
            }
            try await frida.stop()
            try record("frida-stop", frida.state.rawValue)
            await stop()
            profile.writableSystem = false
            try ProfileStore(paths: paths).save([profile])
            try await boot(profile)
            let hidden = try await session.runAsRoot("if [ -e \(systemMarker) ]; then echo leaked; else echo hidden; fi", mountMaster: true)
            try assertProof(hidden.output, expected: "hidden", message: "Disabled system overlay leaked its marker")
            try record("system-disabled", "Stock system hides the overlay marker")
            await stop()
            profile.writableSystem = true
            try ProfileStore(paths: paths).save([profile])
            try await boot(profile)
            try assertProof(try await adb(["shell", "cat", systemMarker]), expected: token, message: "Re-enabled system overlay lost data")
            await stop()
            let backup = root.deletingLastPathComponent().appendingPathComponent(root.lastPathComponent + "-regression.mandroidebackup")
            let archives = DeviceArchiveService(paths: paths)
            _ = try await archives.backup(id: profile.id, to: backup)
            let cloned = try await archives.clone(id: profile.id, name: "Regression clone")
            // Only this marked test root and its explicitly selected test profile can be removed.
            _ = try DeviceRemoval(paths: paths).remove(id: profile.id)
            try await boot(cloned)
            try assertProof(try await adb(["shell", "cat", marker]), expected: token, message: "Clone lost userdata")
            try assertProof(try await adb(["shell", "cat", systemMarker]), expected: token, message: "Clone lost system overlay")
            _ = try await session.runAsRoot("printf changed > \(marker); sync")
            await stop()
            try record("backup-clone-independent", "Clone booted after deleting only the disposable source; root, userdata and /system retained")
            let restored = try await archives.restore(from: backup, name: "Regression restored")
            try await boot(restored)
            try assertProof(try await adb(["shell", "cat", marker]), expected: token, message: "New restore lost userdata")
            try assertProof(try await adb(["shell", "cat", systemMarker]), expected: token, message: "New restore lost system overlay")
            await stop()
            try record("restore-new", "New UUID boots with correct userdata, root and overlay")
            let replaced = try await archives.restore(from: backup, name: cloned.name, replacingID: cloned.id)
            try await boot(replaced)
            try assertProof(try await adb(["shell", "cat", marker]), expected: token, message: "Replacement restore did not revert modified userdata")
            guard replaced.id == cloned.id else { throw MandroidError.message("Replacement restore changed the target UUID") }
            await stop()
            try record("restore-replace", "Target UUID retained and changed userdata reverted")
            try JSONSerialization.data(withJSONObject: ["passed": failures.isEmpty, "completed": true, "failures": failures, "api": profile.androidVersion.rawValue, "flavor": profile.imageFlavor.rawValue, "checks": checks], options: [.prettyPrinted, .sortedKeys]).write(to: reportURL, options: .atomic)
            print(failures.isEmpty ? "REGRESSION_PASSED" : "REGRESSION_COMPLETED_WITH_FAILURES", reportURL.path)
        } catch {
            await stop()
            try? JSONSerialization.data(withJSONObject: ["passed": false, "error": error.localizedDescription, "checks": checks], options: [.prettyPrinted, .sortedKeys]).write(to: reportURL, options: .atomic)
            print(session.log)
            throw error
        }
    }
}
