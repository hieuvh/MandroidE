import AppKit
import MandroidCore
import UniformTypeIdentifiers

extension AppModel {
    func chooseBackup(_ profile: DeviceProfile) {
        guard canArchive(profile) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mandroideBackup]
        panel.nameFieldStringValue = profile.name.replacingOccurrences(of: "/", with: "-") + ".mandroidebackup"
        panel.message = "Lưu ứng dụng, tài khoản và dữ liệu Android của máy đã tắt. Chọn một tên sao lưu mới."
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        perform(kind: .archive) {
            defer { self.archiveProgress = nil }
            _ = try await self.deviceArchives.backup(id: profile.id, to: destination, activeDeviceID: self.session.profileID, onProgress: self.archiveProgressHandler())
            self.notice = "Đã sao lưu \(profile.name) tại \(destination.path)."
            NSWorkspace.shared.activateFileViewerSelecting([destination])
        }
    }

    func chooseRestore() {
        guard canManageArchives else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.mandroideBackup]
        panel.canChooseDirectories = true; panel.canChooseFiles = true
        panel.allowsMultipleSelection = false; panel.treatsFilePackagesAsDirectories = false
        panel.message = "Chọn gói .mandroidebackup để xem và khôi phục."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        prepareRestore(file)
    }

    func prepareRestore(_ file: URL) {
        guard canManageArchives else { errorMessage = "Tắt máy ảo và chờ thao tác hiện tại hoàn tất trước khi khôi phục."; return }
        do { pendingRestore = PendingDeviceRestore(url: file, manifest: try DeviceArchiveService.inspect(file)) }
        catch { errorMessage = error.localizedDescription }
    }

    func cloneDevice(_ profile: DeviceProfile, name: String) {
        guard canArchive(profile) else { return }
        deviceToClone = nil
        perform(kind: .archive) {
            defer { self.archiveProgress = nil }
            let created = try await self.deviceArchives.clone(id: profile.id, name: name, activeDeviceID: self.session.profileID, onProgress: self.archiveProgressHandler())
            try self.reloadProfiles(selecting: created.id)
            self.notice = "Đã nhân bản \(profile.name) thành \(created.name)."
        }
    }

    func restoreDevice(_ pending: PendingDeviceRestore, name: String, replacingID: UUID?) {
        guard canManageArchives else { return }
        pendingRestore = nil
        perform(kind: .archive) {
            defer { self.archiveProgress = nil }
            let restored = try await self.deviceArchives.restore(from: pending.url, name: name, replacingID: replacingID,
                                                                 activeDeviceID: self.session.profileID, onProgress: self.archiveProgressHandler())
            try self.reloadProfiles(selecting: restored.id)
            self.notice = "Đã khôi phục \(restored.name)."
        }
    }

    private func reloadProfiles(selecting id: UUID) throws {
        profiles = try ProfileStore(paths: paths).load(); selectedID = id
        magiskProfiles = Set(profiles.filter { MagiskInstallation.isInstalled(paths: paths, profile: $0) }.map(\.id))
        refreshRuntimes()
    }

    private func archiveProgressHandler() -> DeviceArchiveService.Progress {
        { [weak self] progress in
            Task { @MainActor [weak self] in
                guard let self, self.isWorking else { return }
                self.archiveProgress = progress
            }
        }
    }
}
