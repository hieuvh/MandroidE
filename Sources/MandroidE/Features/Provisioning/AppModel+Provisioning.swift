import AppKit
import MandroidCore
import UniformTypeIdentifiers

extension AppModel {
    func prepareRuntime() {
        guard let selected, session.state == .stopped else { return }
        pendingProvisionID = nil
        perform(kind: .provisioning) {
            self.notice = "Checking stable packages from Google…"
            defer { self.notice = nil }
            self.pendingPlan = try await SDKRepository.resolve(flavor: selected.imageFlavor, version: selected.androidVersion)
            self.showLicenses = true
        }
    }

    func acceptAndInstall() {
        guard let plan = pendingPlan else { return }
        showLicenses = false
        installProgress = InstallProgress(message: "Preparing…", fraction: 0)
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
            self.session.appendLog("Installed the \(try plan.androidVersion().title) \(flavor.title) runtime from Google.")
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
            workStatus = "Preparing \(profile.androidVersion.title)…"
            let plan = try await SDKRepository.resolve(flavor: profile.imageFlavor, version: profile.androidVersion)
            pendingPlan = plan
            if !RuntimeInstaller(paths: paths).licensesAccepted(for: plan) { showLicenses = true; return }
            installProgress = InstallProgress(message: "Installing runtime…", fraction: 0)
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
        workStatus = "Starting \(profile.androidVersion.title)…"
        if profile.writableSystem, profile.imageFlavor.supportsRoot, !profile.rootEnabled {
            profile.rootEnabled = true
            guard update(profile) else { throw MandroidError.message("Unable to save writable /system settings.") }
        }
        if profile.automaticRoot, profile.imageFlavor == .googlePlay, !profile.magiskEnabled,
           MagiskInstallation.isInstalled(paths: paths, profile: profile) {
            profile.magiskEnabled = true
            guard update(profile) else { throw MandroidError.message("Unable to save root settings.") }
        }
        activeDisplayMode = profile.displayMode
        isEditingGameControls = false
        videoView.configure(controls: profile.gameControls)
        try await session.start(profile, headless: profile.displayMode == .embedded)
        try await startDisplay()
        if profile.automaticRoot, profile.imageFlavor == .googlePlay, !profile.magiskEnabled {
            workStatus = "Installing Magisk \(MagiskRelease.compatible(with: profile.androidVersion).version)…"
            try await session.installMagisk(for: profile)
            magiskProfiles.insert(profile.id)
            await display.stop(); await session.stop()
            profile.magiskEnabled = true
            guard update(profile) else { throw MandroidError.message("Unable to save Magisk settings.") }
            workStatus = "Rebooting with Magisk…"
            try await session.start(profile, headless: activeDisplayMode == .embedded)
            try await startDisplay()
        }
        let hadSystemOverlay = try await session.hasManagedSystemOverlay()
        do {
            if profile.automaticRoot, session.magiskAvailable {
                workStatus = "Grant Shell access in the Magisk dialog to finish root setup…"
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
            workStatus = "Rebooting to apply writable /system settings…"
            try? await frida.stop()
            await capturePolicy.stop()
            await display.stop(); await session.stop()
            try await session.start(profile, headless: activeDisplayMode == .embedded)
            try await startDisplay()
            if session.magiskAvailable { try await session.verifyMagiskRoot() }
            guard try await !session.prepareSystemWriteBoot() else {
                throw MandroidError.message("The /system write layer did not start during boot. Check its boot.log.")
            }
        }
        if profile.writableSystem {
            workStatus = "Verifying /system write access…"
            notice = try await session.remountSystem()
        } else {
            notice = "Disabled the /system write layer and restored the original system."
        }
        await applyCapturePolicy(profile)
    }
}
