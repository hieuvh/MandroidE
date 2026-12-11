import AppKit
import MandroidCore
import UniformTypeIdentifiers

extension AppModel {
    func applyCapturePolicy(_ profile: DeviceProfile) async {
        guard profile.disableSecureFlag else { return }
        do { try await capturePolicy.start(emulator: session) }
        catch { session.appendLog("FLAG_SECURE: \(error.localizedDescription)") }
    }

    func toggleRoot(_ enabled: Bool) {
        guard var selected, selected.imageFlavor.supportsRoot else { return }
        if selectedIsRunning {
            perform(kind: .tools) {
                try await self.session.setRoot(enabled)
                selected.rootEnabled = enabled; self.update(selected)
                if enabled { await self.applyCapturePolicy(selected) }
            }
        } else {
            selected.rootEnabled = enabled; selected.automaticRoot = enabled; update(selected)
        }
    }

    func chooseAPK() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "apk") ?? .data]
        panel.allowsMultipleSelection = false
        panel.message = "Chọn APK để cài vào máy ảo đang chạy."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        installAPK(file)
    }

    func installAPK(_ file: URL) {
        guard selectedIsRunning, !isWorking else { return }
        perform(kind: .tools) {
            try await self.session.installAPK(file)
            self.notice = "Đã cài \(file.lastPathComponent)."
        }
    }

    func openShell() {
        openShell(root: false)
    }

    func openRootShell() {
        openShell(root: true)
    }

    private func openShell(root: Bool) {
        perform(kind: .tools) {
            let file = try self.session.shellScript(root: root)
            _ = try await CommandRunner.run(URL(fileURLWithPath: "/usr/bin/open"), ["-a", "Terminal", file.path])
        }
    }

    func installMagisk() {
        guard var selected, selectedIsRunning, selected.imageFlavor == .googlePlay, !selected.magiskEnabled else { return }
        perform(kind: .tools) {
            self.showLog = true
            self.workStatus = "Đang cài Magisk. Máy sẽ khởi động lại sau khi vá xong."
            try await self.session.installMagisk(for: selected)
            self.magiskProfiles.insert(selected.id)
            try? await self.frida.stop()
            await self.capturePolicy.stop()
            await self.display.stop()
            await self.session.stop()
            selected.magiskEnabled = true
            guard self.update(selected) else { throw MandroidError.message("Không lưu được chế độ Magisk cho máy ảo.") }
            self.activeDisplayMode = selected.displayMode
            try await self.session.start(selected, headless: selected.displayMode == .embedded)
            try await self.startDisplay()
            self.notice = "Magisk đã hoạt động. Chọn Xác minh root và cấp quyền cho Shell trong Android."
        }
    }

    func toggleMagisk(_ enabled: Bool) {
        guard var selected, !configurationLocked, selected.imageFlavor == .googlePlay else { return }
        guard !enabled || selectedHasMagisk else {
            errorMessage = "Khởi động máy Google Play với Magisk tắt, rồi chọn Cài Magisk trước."; return
        }
        selected.magiskEnabled = enabled; selected.automaticRoot = enabled
        if !enabled { selected.writableSystem = false }
        update(selected)
    }

    func detectFridaVersion() {
        perform(kind: .tools) {
            self.fridaVersion = await FridaArtifact.hostVersion() ?? ""
            self.notice = self.fridaVersion.isEmpty ? "Không tìm thấy Frida CLI trên Mac. Để trống để dùng bản server mới nhất, hoặc nhập phiên bản client của bạn." : "Đã chọn Frida \(self.fridaVersion) giống client trên Mac."
        }
    }

    func startFrida() {
        guard selectedIsRunning else { return }
        perform(kind: .tools) {
            if self.session.magiskAvailable, self.session.rootActive != true { try await self.session.verifyMagiskRoot() }
            let value = self.fridaVersion.trimmingCharacters(in: .whitespacesAndNewlines)
            try await self.frida.start(version: value.isEmpty ? nil : value, emulator: self.session)
        }
    }

    func stopFrida() { perform(kind: .tools) { try await self.frida.stop() } }

    func prepareFridaAPI32() {
        guard let selected, selectedIsRunning, selected.id == session.profileID,
              selected.imageFlavor == .googlePlay, selected.androidVersion == .android12L else { return }
        perform(kind: .tools) {
            if self.session.rootActive != true { try await self.session.verifyMagiskRoot() }
            try await self.frida.stop()
            try await self.session.disableZygiskForFridaAPI32()
            self.workStatus = "Đang khởi động lại để áp dụng cấu hình Frida API 32…"
            await self.capturePolicy.stop()
            await self.display.stop()
            await self.session.stop()
            try await self.launch(id: selected.id)
            if self.session.rootActive != true { try await self.session.verifyMagiskRoot() }
            try await self.session.verifyFridaCompatibility()
            await self.applyCapturePolicy(selected)
            self.notice = "Đã tắt Zygisk và khởi động nguội lại máy ảo. Có thể chạy Frida API 32."
        }
    }

    func copyFridaCommand() {
        guard let command = frida.clientCommand else { return }
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(command, forType: .string)
    }

    func copyAndroid12JavaTemplate() {
        let script = """
        // Android 12: client/server Frida 16.7.19.
        Java.perform(() => {
          Java.scheduleOnMainThread(() => {
            Java.deoptimizeEverything();
            // Đặt các hook Java của bạn tại đây.
          });
        });
        """
        NSPasteboard.general.clearContents(); NSPasteboard.general.setString(script, forType: .string)
    }

    func copyAndroid12LJavaTemplate() {
        do {
            let script = try FridaJavaTemplate.android12L(legacy: fridaVersion.trimmingCharacters(in: .whitespacesAndNewlines) == "16.7.19")
            NSPasteboard.general.clearContents(); NSPasteboard.general.setString(script, forType: .string)
            notice = "Đã sao chép mẫu Java API 32. Giữ shim và hook trong cùng một agent."
        } catch { errorMessage = "Không thể đọc mẫu Java API 32: \(error.localizedDescription)" }
    }

    func verifyMagiskRoot() { perform(kind: .tools) {
        try await self.session.verifyMagiskRoot()
        if let profile = self.selected { await self.applyCapturePolicy(profile) }
    } }

    func openMagisk() { perform(kind: .tools) { try await self.session.openMagisk() } }

    func key(_ code: Int) {
        if display.state == .streaming { display.key(UInt32(clamping: code)); return }
        perform(kind: .tools) { try await self.session.key(code) }
    }

    func openPlayStore() { perform(kind: .tools) { try await self.session.openPlayStore() } }

    func remountSystem() {
        guard let selected, selectedIsRunning else { return }
        perform(kind: .tools) { try await self.activateSystemWrites(selected) }
    }

    func saveScreenshot() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "Android-\(Int(Date().timeIntervalSince1970)).png"
        guard panel.runModal() == .OK, let file = panel.url else { return }
        perform(kind: .tools) {
            try await self.session.screenshot(to: file)
            NSWorkspace.shared.activateFileViewerSelecting([file])
        }
    }

    func revealData() {
        do {
            try paths.prepareDirectories()
            NSWorkspace.shared.open(paths.root)
        } catch { errorMessage = error.localizedDescription }
    }

    func revealEmulatorLog() {
        if let file = session.logURL { NSWorkspace.shared.activateFileViewerSelecting([file]) }
    }
}
