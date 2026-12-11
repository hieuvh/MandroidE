import AppKit
import MandroidCore
import UniformTypeIdentifiers

extension AppModel {
    func chooseBackup(_ profile: DeviceProfile) {
        guard canArchive(profile) else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.mandroideBackup]
        panel.nameFieldStringValue = profile.name.replacingOccurrences(of: "/", with: "-") + ".mandroidebackup"
        panel.message = "Save apps, accounts, and Android data from the stopped device. Choose a new backup name."
        guard panel.runModal() == .OK, let destination = panel.url else { return }
        perform(kind: .archive) {
            defer { self.archiveProgress = nil }
            _ = try await self.deviceArchives.backup(id: profile.id, to: destination, activeDeviceID: self.session.profileID, onProgress: self.archiveProgressHandler())
            self.notice = "Backed up \(profile.name) to \(destination.path)."
            NSWorkspace.shared.activateFileViewerSelecting([destination])
        }
    }

    func chooseRestore() {
        guard canManageArchives else { return }
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.mandroideBackup]
        panel.canChooseDirectories = true; panel.canChooseFiles = true
        panel.allowsMultipleSelection = false; panel.treatsFilePackagesAsDirectories = false
        panel.message = "Select a .mandroidebackup package to inspect and restore."
        guard panel.runModal() == .OK, let file = panel.url else { return }
        prepareRestore(file)
    }

    func prepareRestore(_ file: URL) {
        guard canManageArchives else { errorMessage = "Stop the device and wait for the current operation to finish before restoring."; return }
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
            self.notice = "Cloned \(profile.name) as \(created.name)."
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
            self.notice = "Restored \(restored.name)."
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
