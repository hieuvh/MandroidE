import Foundation
import MandroidCore

@main struct MandroidEProbe {
    @MainActor static func main() async {
        do { try await run() }
        catch { print("PROBE_FAILED", error.localizedDescription); exit(1) }
    }
    @MainActor static func run() async throws {
        let args = CommandLine.arguments
        if [4, 5, 6].contains(args.count), args[1] == "regression-runtimes" {
            let versions: [AndroidVersion]
            if args.count >= 5 {
                guard let api = Int(args[4]), let version = AndroidVersion(rawValue: api) else { throw MandroidError.message("Expected Android API 31–35") }
                versions = [version]
            } else { versions = [.android12L, .android13, .android14] }
            let flavors: [SystemImageFlavor]
            if args.count == 6 {
                guard let flavor = SystemImageFlavor(rawValue: args[5]) else { throw MandroidError.message("Expected default or google_apis_playstore") }
                flavors = [flavor]
            } else { flavors = [.aosp, .googlePlay] }
            try await regressionRuntimes(root: URL(fileURLWithPath: args[2]), metadata: URL(fileURLWithPath: args[3]), versions: versions, flavors: flavors)
            return
        }
        if [5, 6].contains(args.count), args[1] == "regression", let id = UUID(uuidString: args[3]) {
            guard args.count == 5 || args[5] == "--continue-frida-failure" else { throw MandroidError.message("Unknown regression option") }
            try await regression(root: URL(fileURLWithPath: args[2]), id: id, apk: URL(fileURLWithPath: args[4]), continueFridaFailure: args.count == 6)
            return
        }
        if args.count == 5, args[1] == "regression-capture", let id = UUID(uuidString: args[3]) {
            try await regressionCapture(root: URL(fileURLWithPath: args[2]), id: id, apk: URL(fileURLWithPath: args[4]))
            return
        }
        if [4, 5].contains(args.count), args[1] == "gaming-smoke" {
            guard let version = args.count == 5 ? AndroidVersion(rawValue: Int(args[4]) ?? 0) : .android15 else {
                throw MandroidError.message("Gaming smoke requires API 31–35")
            }
            try await gamingSmoke(root: URL(fileURLWithPath: args[2]), apk: URL(fileURLWithPath: args[3]), androidVersion: version)
            return
        }
        if args.count == 4, args[1] == "archive-smoke" {
            try await archiveSmoke(root: URL(fileURLWithPath: args[2]), backup: URL(fileURLWithPath: args[3]))
            return
        }
        if args.count == 4, args[1] == "stream" {
            let paths = RuntimePaths(root: URL(fileURLWithPath: args[2]))
            let display = AndroidDisplaySession(paths: paths)
            display.onVideoEvent = { event in
                if case .dimensions(let size) = event { print("VIDEO_SIZE", size.width, size.height); fflush(nil) }
            }
            do {
                try await display.start(serial: args[3])
                for _ in 0..<150 {
                    if display.receivedFrames >= 1 { break }
                    try await Task.sleep(for: .milliseconds(100))
                }
                print("VIDEO_FRAMES", display.receivedFrames, "STATE", display.state.rawValue)
                guard display.receivedFrames >= 1 else { throw MandroidError.message(display.lastError ?? "No video frames") }
                await display.stop()
            } catch { await display.stop(); throw error }
            return
        }
        let needsStopFile = args.count > 1 && ["frida", "system-hold", "boot-hold", "stock-hold"].contains(args[1])
        guard (needsStopFile ? args.count == 5 : args.count == 4), let id = UUID(uuidString: args[3]) else {
            print("Usage: MandroidEProbe patch|boot|verify|screen|system|system-stock <runtime-root> <device-uuid>; frida|system-hold|boot-hold|stock-hold <runtime-root> <device-uuid> <stop-file>; stream <runtime-root> <serial>; archive-smoke <disposable-root> <backup-output>")
            return
        }
        let paths = RuntimePaths(root: URL(fileURLWithPath: args[2]))
        guard var profile = try ProfileStore(paths: paths).load().first(where: { $0.id == id }) else {
            throw MandroidError.message("Unknown profile")
        }
        let session = EmulatorSession(paths: paths)
        do {
            profile.magiskEnabled = profile.imageFlavor == .googlePlay && !["patch", "stock", "stock-software", "stock-audio", "stock-hold"].contains(args[1])
            if ["system", "system-hold"].contains(args[1]) {
                profile.writableSystem = true
                if profile.imageFlavor.supportsRoot { profile.rootEnabled = true }
            }
            if args[1] == "system-stock" { profile.writableSystem = false }
            if args[1] == "stock-software" { profile.softwareGraphics = true }
            try await session.start(profile, headless: true, muteAudio: args[1] != "stock-audio")
            print("BOOTED", session.serial ?? "", "Magisk:", session.magiskAvailable)
            fflush(nil)
            if session.magiskAvailable, ["system", "system-stock", "system-hold", "frida"].contains(args[1]) {
                try await session.verifyMagiskRoot()
                if try await session.prepareSystemWriteBoot() {
                    await session.stop()
                    try await session.start(profile, headless: true, muteAudio: true)
                    try await session.verifyMagiskRoot()
                    guard try await !session.prepareSystemWriteBoot() else { throw MandroidError.message("Early /system boot hook failed") }
                }
            }
            if ["boot-hold", "stock-hold"].contains(args[1]) {
                print("BOOT_READY", session.serial ?? ""); fflush(nil)
                let deadline = Date().addingTimeInterval(600)
                while Date() < deadline, !FileManager.default.fileExists(atPath: args[4]) {
                    try await Task.sleep(for: .seconds(1))
                }
            } else if args[1] == "system-hold" {
                if session.magiskAvailable { try await session.verifyMagiskRoot() }
                do { print("SYSTEM_WRITE", try await session.remountSystem()) }
                catch { print("SYSTEM_WARNING", error.localizedDescription) }
                print("SYSTEM_READY", session.serial ?? ""); fflush(nil)
                let deadline = Date().addingTimeInterval(600)
                while Date() < deadline, !FileManager.default.fileExists(atPath: args[4]) {
                    try await Task.sleep(for: .seconds(1))
                }
            } else if args[1] == "system" || args[1] == "system-stock" {
                if session.magiskAvailable { try await session.verifyMagiskRoot() }
                if args[1] == "system" {
                    print("SYSTEM_WRITE", try await session.remountSystem())
                    // A repeat activation must re-verify the existing mount, not
                    // create another overlay or format the persisted backing.
                    print("SYSTEM_REVERIFY", try await session.remountSystem())
                    let marker = "/system/.mandroide-persistence-probe"
                    let previous = try await session.runAsRoot("if [ -f \(marker) ]; then cat \(marker); else echo absent; fi", mountMaster: true)
                    print("SYSTEM_PREVIOUS", previous.output.trimmingCharacters(in: .whitespacesAndNewlines))
                    let result = try await session.runAsRoot("set -e; printf verified-\(profile.androidVersion.rawValue) > \(marker); chmod 0644 \(marker); test -f /system/build.prop; test -d /system/bin; getenforce; grep ' /system ' /proc/mounts; sync", mountMaster: true)
                    print("SYSTEM_PROOF", result.output)
                } else {
                    guard try await !session.hasManagedSystemOverlay() else { throw MandroidError.message("System overlay is still mounted while disabled") }
                    let result = try await session.runAsRoot("if [ -e /system/.mandroide-persistence-probe ]; then echo leaked; exit 1; fi; echo SYSTEM_STOCK_READONLY; grep ' /system ' /proc/mounts || true", mountMaster: true)
                    print(result.output)
                }
            } else if args[1] == "frida" {
                let frida = FridaSession(paths: paths)
                do {
                    if session.magiskAvailable { try await session.verifyMagiskRoot() }
                    if profile.writableSystem {
                        print("SYSTEM_WRITE", try await session.remountSystem())
                    }
                    let version = ProcessInfo.processInfo.environment["MANDROIDE_PROBE_FRIDA_VERSION"] ?? "17.31.1"
                    try await frida.start(version: version, emulator: session)
                    print("FRIDA_READY", session.serial ?? "", frida.port ?? "", "UID0", session.rootActive == true)
                    fflush(nil)
                    let deadline = Date().addingTimeInterval(1_200)
                    while Date() < deadline {
                        if args.count == 5, FileManager.default.fileExists(atPath: args[4]) { break }
                        guard frida.state == .running else { throw MandroidError.message(frida.lastError ?? "Frida stopped") }
                        try await Task.sleep(for: .seconds(1))
                    }
                    try await frida.stop()
                } catch { try? await frida.stop(); throw error }
            } else if args[1] == "screen", let serial = session.serial {
                let display = AndroidDisplaySession(paths: paths)
                display.onVideoEvent = { event in
                    if case .dimensions(let size) = event { print("VIDEO_SIZE", size.width, size.height); fflush(nil) }
                }
                do {
                    try await display.start(serial: serial)
                    for _ in 0..<100 {
                        if display.receivedFrames >= 1 { break }
                        try await Task.sleep(for: .milliseconds(100))
                    }
                    print("VIDEO_FRAMES", display.receivedFrames, "STATE", display.state.rawValue)
                    guard display.receivedFrames >= 1 else { throw MandroidError.message(display.lastError ?? "No video frames") }
                    await display.stop()
                } catch { await display.stop(); throw error }
            } else if args[1] == "patch" {
                try await session.installMagisk(for: profile)
                print("PATCHED", MagiskInstallation.ramdisk(paths: paths, profile: profile).path)
            } else if args[1] == "verify" {
                try await session.verifyMagiskRoot()
                print("ROOT", session.rootActive == true)
            }
            print(session.log)
            await session.stop()
        } catch {
            print(session.log)
            await session.stop()
            throw error
        }
    }

    struct TouchProof: Codable {
        struct Point: Codable { let id: Int; let x: Double; let y: Double }
        struct Event: Codable { let action: Int; let count: Int; let points: [Point] }
        let maximum: Int
        let active: Int
        let events: [Event]
    }
    @MainActor static func gamingSmoke(root: URL, apk: URL, androidVersion: AndroidVersion = .android15) async throws {
        let paths = RuntimePaths(root: root)
        guard FileManager.default.fileExists(atPath: root.appendingPathComponent(".gaming-smoke-root").path),
              try ProfileStore(paths: paths).load().isEmpty else { throw MandroidError.message("Gaming smoke requires a marked, empty disposable root") }
        let lock = try RuntimeDataLock(paths: paths); defer { withExtendedLifetime(lock) {} }
        _ = try RuntimeRecovery.recover(paths: paths)
        var profile = DeviceProfile(name: "Gaming smoke", rootEnabled: true, imageFlavor: .aosp, androidVersion: androidVersion,
                                    hardware: DeviceHardware(width: 720, height: 1280, density: 320, dataDiskGB: 8), gameControls: GameControls(enabled: true))
        let session = EmulatorSession(paths: paths)
        let display = AndroidDisplaySession(paths: paths)
        var input = GameInputEngine()
        display.onReleaseInput = { [weak display] in
            guard let display else { return [] }
            return input.releaseAll(dimensions: display.dimensions).map(\.packet)
        }
        func emit(_ events: [TouchEvent]) {
            var data = Data(); for event in events { data.append(event.packet) }; if !data.isEmpty { display.send(data) }
        }
        do {
            for landscape in [false, true] {
                if landscape { profile.hardware.width = 1280; profile.hardware.height = 720; profile.hardware.density = 240 }
                try ProfileStore(paths: paths).save([profile])
                print("GAMING_BOOT", landscape ? "landscape" : "portrait"); fflush(nil)
                try await session.start(profile, headless: true, muteAudio: true)
                let hardware = try await session.runAsRoot("wm size; wm density; df -k /data")
                print("GUEST_HARDWARE", hardware.output); fflush(nil)
                guard hardware.output.contains("\(profile.hardware.width)x\(profile.hardware.height)"), hardware.output.contains("density: \(profile.hardware.density)") else {
                    throw MandroidError.message("Guest resolution / density did not match profile")
                }
                let diskLine = hardware.output.split(whereSeparator: \.isNewline).last?.split(whereSeparator: \.isWhitespace)
                guard let diskLine, diskLine.count >= 2, let blocks = Int64(diskLine[1]), blocks > 7 * 1024 * 1024 else {
                    throw MandroidError.message("Guest userdata partition did not grow to requested 8 GB")
                }
                try await session.installAPK(apk)
                _ = try await session.runAsRoot("am force-stop app.mandroide.gamingprobe; rm -f /data/user/0/app.mandroide.gamingprobe/files/state.json; am start -W -n app.mandroide.gamingprobe/.MainActivity")
                try await display.start(serial: session.serial!, quality: .balanced)
                for _ in 0..<100 {
                    if display.state == .streaming { break }
                    try await Task.sleep(for: .milliseconds(100))
                }
                guard display.state == .streaming, display.dimensions == VideoDimensions(width: profile.hardware.width, height: profile.hardware.height) else {
                    throw MandroidError.message(display.lastError ?? "Stream dimensions did not match hardware")
                }
                let size = display.dimensions, controls = profile.gameControls
                emit(input.key(13, down: true, controls: controls, dimensions: size)!)
                emit(input.key(2, down: true, controls: controls, dimensions: size)!)
                emit(input.touch(id: 0, phase: .down, x: size.width * 4 / 5, y: size.height / 2, dimensions: size))
                emit(input.touch(id: 2, phase: .down, x: size.width / 5, y: size.height / 2, dimensions: size))
                emit(input.key(GameActionKey.space.keyCode, down: true, controls: controls, dimensions: size)!)
                await display.flushInput()
                let combined = try await waitTouchProof(session, active: 4, minimum: 4)
                guard let points = combined.events.last?.points, points.count == 4,
                      input.contacts.values.allSatisfy({ contact in points.contains { abs($0.x - Double(contact.x)) <= 2 && abs($0.y - Double(contact.y)) <= 2 } }) else {
                    throw MandroidError.message("Android touch coordinates did not match WASD/mouse/action contacts")
                }
                emit(input.key(13, down: false, controls: controls, dimensions: size)!)
                emit(input.releaseKeyboard(dimensions: size))
                await display.flushInput()
                _ = try await waitTouchProof(session, active: 2, minimum: 4)
                emit(input.release(id: 0, dimensions: size)); emit(input.release(id: 2, dimensions: size))
                await display.flushInput()
                let idle = try await waitTouchProof(session, active: 0, minimum: 4)
                guard idle.events.contains(where: { $0.action == 5 }), idle.events.contains(where: { $0.action == 6 }), idle.events.last?.action == 1 else {
                    throw MandroidError.message("Android did not receive POINTER_DOWN/POINTER_UP and final UP")
                }
                emit(input.key(13, down: true, controls: controls, dimensions: size)!)
                emit(input.mouseLook(deltaX: 20, deltaY: -8, controls: controls.fps, dimensions: size))
                emit(input.fpsButton(.fire, down: true, controls: controls.fps, dimensions: size))
                emit(input.fpsButton(.aim, down: true, controls: controls.fps, dimensions: size))
                await display.flushInput()
                let fpsStart = try await waitTouchProof(session, active: 4, minimum: 4, contacts: Array(input.contacts.values))
                emit(input.mouseLook(deltaX: 800, deltaY: 0, controls: controls.fps, dimensions: size))
                await display.flushInput()
                let fpsMoved = try await waitTouchProof(session, active: 4, minimum: 4, contacts: Array(input.contacts.values), minimumEvents: fpsStart.events.count + 3)
                guard fpsMoved.events.filter({ $0.action == 6 }).count > fpsStart.events.filter({ $0.action == 6 }).count else {
                    throw MandroidError.message("Camera did not rebase while WASD/fire/aim stayed held")
                }
                emit(input.releaseAll(dimensions: size))
                await display.flushInput()
                _ = try await waitTouchProof(session, active: 0, minimum: 4)
                print("FPS_CHECK", "camera+WASD+fire+aim", "rebasing", fpsMoved.events.count - fpsStart.events.count); fflush(nil)
                for id in 100..<103 { emit(input.touch(id: UInt64(id), phase: .down, x: size.width * (id - 98) / 5, y: size.height / 2, dimensions: size)) }
                await display.flushInput()
                _ = try await waitTouchProof(session, active: 3, minimum: 4)
                await display.stop()
                let final = try await waitTouchProof(session, active: 0, minimum: 4)
                try JSONEncoder().encode(final).write(to: root.deletingLastPathComponent().appendingPathComponent(landscape ? "landscape-touch.json" : "portrait-touch.json"))
                print("TOUCH_PROOF", "maximum", final.maximum, "active", final.active, "events", final.events.count); fflush(nil)
                await session.stop()
            }
            print("GAMING_SMOKE_PASSED"); fflush(nil)
        } catch {
            print(session.log); await display.stop(); await session.stop(); throw error
        }
    }
    @MainActor static func waitTouchProof(_ session: EmulatorSession, active: Int, minimum: Int, contacts: [TouchEvent] = [], minimumEvents: Int = 0) async throws -> TouchProof {
        var last: TouchProof?
        for _ in 0..<50 {
            if let result = try? await session.runAsRoot("cat /data/user/0/app.mandroide.gamingprobe/files/state.json", timeout: 5),
               let proof = try? JSONDecoder().decode(TouchProof.self, from: Data(result.output.utf8)) {
                last = proof
                let coordinatesMatch = contacts.allSatisfy { contact in
                    proof.events.last?.points.contains { abs($0.x - Double(contact.x)) <= 2 && abs($0.y - Double(contact.y)) <= 2 } == true
                }
                if proof.active == active, proof.maximum >= minimum, proof.events.count >= minimumEvents, coordinatesMatch {
                    print("TOUCH_CHECK", active, "events", proof.events.count); fflush(nil); return proof
                }
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        throw MandroidError.message("Android touch proof did not reach expected active=\(active), maximum>=\(minimum); observed active=\(last?.active ?? -1), max=\(last?.maximum ?? -1), actions=\(last?.events.suffix(5).map(\.action) ?? [])")
    }

    /// Disposable-root integration check. Refuse to use an existing device list.
    @MainActor static func archiveSmoke(root: URL, backup: URL) async throws {
        let paths = RuntimePaths(root: root)
        guard FileManager.default.fileExists(atPath: root.appendingPathComponent(".archive-smoke-root").path),
              try ProfileStore(paths: paths).load().isEmpty else { throw MandroidError.message("Archive smoke requires a marked, empty disposable root") }
        let lock = try RuntimeDataLock(paths: paths)
        defer { withExtendedLifetime(lock) {} }
        _ = try RuntimeRecovery.recover(paths: paths)
        let source = DeviceProfile(name: "Archive smoke source", rootEnabled: true, imageFlavor: .aosp)
        try ProfileStore(paths: paths).save([source])
        let session = EmulatorSession(paths: paths)
        let archives = DeviceArchiveService(paths: paths)
        let marker = "/data/local/tmp/mandroide-archive-proof"
        let proof = "archive-" + UUID().uuidString
        let progress: DeviceArchiveService.Progress = { print($0.message); fflush(nil) }
        do {
            try await session.start(source, headless: true, muteAudio: true)
            _ = try await session.runAsRoot("printf '\(proof)' > \(marker); sync")
            await session.stop()
            _ = try await archives.backup(id: source.id, to: backup, onProgress: progress)
            let cloned = try await archives.clone(id: source.id, name: "Archive smoke clone", onProgress: progress)
            _ = try DeviceRemoval(paths: paths).remove(id: source.id)
            try await session.start(cloned, headless: true, muteAudio: true)
            let cloneValue = try await session.runAsRoot("cat \(marker)")
            guard cloneValue.output.trimmingCharacters(in: .whitespacesAndNewlines) == proof else { throw MandroidError.message("Clone lost userdata after deleting source") }
            _ = try await session.runAsRoot("printf changed > \(marker); sync")
            await session.stop()
            let restored = try await archives.restore(from: backup, name: "Archive smoke restored", onProgress: progress)
            try await session.start(restored, headless: true, muteAudio: true)
            let restoredValue = try await session.runAsRoot("cat \(marker)")
            guard restoredValue.output.trimmingCharacters(in: .whitespacesAndNewlines) == proof else { throw MandroidError.message("Restored machine lost userdata") }
            await session.stop()
            let replaced = try await archives.restore(from: backup, name: cloned.name, replacingID: cloned.id, onProgress: progress)
            try await session.start(replaced, headless: true, muteAudio: true)
            let replacedValue = try await session.runAsRoot("cat \(marker)")
            guard replaced.id == cloned.id, replacedValue.output.trimmingCharacters(in: .whitespacesAndNewlines) == proof else { throw MandroidError.message("In-place restore failed") }
            await session.stop()
            print("ARCHIVE_SMOKE_PASSED", "source", source.id, "clone", cloned.id, "restored", restored.id)
            print(session.log)
        } catch { print(session.log); await session.stop(); throw error }
    }
}
