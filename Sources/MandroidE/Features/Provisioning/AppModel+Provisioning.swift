import AppKit
import MandroidCore
import UniformTypeIdentifiers

extension AppModel {
    func prepareRuntime() {
        guard let selected, session.state == .stopped else { return }
        pendingProvisionID = nil
        perform(kind: .provisioning) {
            self.notice = "Đang kiểm tra các gói ổn định từ Google…"
            defer { self.notice = nil }
            self.pendingPlan = try await SDKRepository.resolve(flavor: selected.imageFlavor, version: selected.androidVersion)
            self.showLicenses = true
        }
    }

    func acceptAndInstall() {
        guard let plan = pendingPlan else { return }
        showLicenses = false
        installProgress = InstallProgress(message: "Đang chuẩn bị…", fraction: 0)
        perform(kind: .provisioning) {
            defer { self.installProgress = nil; self.pendingPlan = nil }
            let model = self
            try await RuntimeInstaller(paths: self.paths).install(plan) { [weak model] progress in
                Task { @MainActor [weak model] in
                    guard let model, model.pendingPlan != nil, model.installProgress != nil else { return }
                    model.installProgress = progress
                }
            }
            self.refreshRuntimes()
            self.magiskProfiles = Set(self.profiles.filter { MagiskInstallation.isInstalled(paths: self.paths, profile: $0) }.map(\.id))
            let flavor = try plan.imageFlavor()
            self.session.appendLog("Đã cài runtime \(try plan.androidVersion().title) \(flavor.title) từ Google.")
            self.pendingPlan = nil
            if let id = self.pendingProvisionID {
                self.pendingProvisionID = nil
                try await self.launch(id: id)
            }
        }
    }

    func start() {
        guard let selected else { return }
        perform(kind: .provisioning) {
            // Persist even the initial default profile before starting the VM.
            try ProfileStore(paths: self.paths).save(self.profiles)
            try await self.launch(id: selected.id)
        }
    }

    func stop() { perform(kind: .provisioning) { try? await self.frida.stop(); await self.capturePolicy.stop(); await self.display.stop(); self.attachDisplay(); await self.session.stop() } }

    func provisionAndStart(id: UUID) async throws {
        guard let profile = profiles.first(where: { $0.id == id }), session.state == .stopped else { return }
        if !paths.isInstalled(for: profile.imageFlavor, version: profile.androidVersion) {
            workStatus = "Đang chuẩn bị \(profile.androidVersion.title)…"
            let plan = try await SDKRepository.resolve(flavor: profile.imageFlavor, version: profile.androidVersion)
            pendingPlan = plan
            if !RuntimeInstaller(paths: paths).licensesAccepted(for: plan) { showLicenses = true; return }
            installProgress = InstallProgress(message: "Đang cài runtime…", fraction: 0)
            defer { installProgress = nil }
            try await RuntimeInstaller(paths: paths).install(plan) { [weak self] progress in
                Task { @MainActor [weak self] in
                    guard let self, self.installProgress != nil else { return }
                    self.installProgress = progress
                }
            }
            refreshRuntimes(); pendingPlan = nil
        }
        pendingProvisionID = nil
        try await launch(id: id)
    }

    func launch(id: UUID) async throws {
        guard var profile = profiles.first(where: { $0.id == id }), session.state == .stopped else { return }
        workStatus = "Đang khởi động \(profile.androidVersion.title)…"
        if profile.writableSystem, profile.imageFlavor.supportsRoot, !profile.rootEnabled {
            profile.rootEnabled = true
            guard update(profile) else { throw MandroidError.message("Không lưu được cấu hình ghi /system.") }
        }
        if profile.automaticRoot, profile.imageFlavor == .googlePlay, !profile.magiskEnabled,
           MagiskInstallation.isInstalled(paths: paths, profile: profile) {
            profile.magiskEnabled = true
            guard update(profile) else { throw MandroidError.message("Không lưu được cấu hình root.") }
        }
        activeDisplayMode = profile.displayMode
        isEditingGameControls = false
        videoView.configure(controls: profile.gameControls)
        try await session.start(profile, headless: profile.displayMode == .embedded)
        try await startDisplay()
        if profile.automaticRoot, profile.imageFlavor == .googlePlay, !profile.magiskEnabled {
            workStatus = "Đang cài Magisk \(MagiskRelease.compatible(with: profile.androidVersion).version)…"
            try await session.installMagisk(for: profile)
            magiskProfiles.insert(profile.id)
            await display.stop(); await session.stop()
            profile.magiskEnabled = true
            guard update(profile) else { throw MandroidError.message("Không lưu được cấu hình Magisk.") }
            workStatus = "Đang khởi động lại với Magisk…"
            try await session.start(profile, headless: activeDisplayMode == .embedded)
            try await startDisplay()
        }
        let hadSystemOverlay = try await session.hasManagedSystemOverlay()
        do {
            if profile.automaticRoot, session.magiskAvailable {
                workStatus = "Cấp quyền cho Shell trong hộp thoại Magisk để hoàn tất root…"
                try await session.openMagisk()
                try await session.verifyMagiskRoot()
            }
            if profile.writableSystem || hadSystemOverlay {
                if session.magiskAvailable, session.rootActive != true { try await session.verifyMagiskRoot() }
                try await activateSystemWrites(profile)
            }
        } catch {
            if !profile.writableSystem, hadSystemOverlay {
                await display.stop(); await session.stop()
            }
            throw error
        }
        await applyCapturePolicy(profile)
    }

    func activateSystemWrites(_ profile: DeviceProfile) async throws {
        if try await session.prepareSystemWriteBoot() {
            workStatus = "Đang khởi động lại để áp dụng tùy chọn ghi /system…"
            try? await frida.stop()
            await capturePolicy.stop()
            await display.stop(); await session.stop()
            try await session.start(profile, headless: activeDisplayMode == .embedded)
            try await startDisplay()
            if session.magiskAvailable { try await session.verifyMagiskRoot() }
            guard try await !session.prepareSystemWriteBoot() else {
                throw MandroidError.message("Lớp ghi /system chưa chạy trong giai đoạn boot. Kiểm tra boot.log của lớp ghi.")
            }
        }
        if profile.writableSystem {
            workStatus = "Đang xác minh ghi /system…"
            notice = try await session.remountSystem()
        } else {
            notice = "Đã tắt lớp ghi /system và trở về hệ thống gốc."
        }
        await applyCapturePolicy(profile)
    }
}
