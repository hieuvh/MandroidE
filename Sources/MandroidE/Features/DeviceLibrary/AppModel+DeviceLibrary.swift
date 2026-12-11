import AppKit
import MandroidCore
import UniformTypeIdentifiers

extension AppModel {
    func canArchive(_ profile: DeviceProfile) -> Bool {
        guard canManageArchives else { return false }
        return DeviceStorage.hasUserData(profile: profile, paths: paths)
    }

    func storageLocked(_ profile: DeviceProfile) -> Bool { DeviceStorage.hasUserData(profile: profile, paths: paths) }

    @discardableResult func update(_ profile: DeviceProfile) -> Bool {
        guard startupFailure == nil else { errorMessage = startupFailure; return false }
        guard let index = profiles.firstIndex(where: { $0.id == profile.id }) else { return false }
        guard profiles[index].imageFlavor == profile.imageFlavor else { return false }
        guard profiles[index].androidVersion == profile.androidVersion else { return false }
        var updated = profiles; updated[index] = profile
        do {
            let previous = profiles[index]
            guard previous.gameControls == profile.gameControls || !isWorking else {
                throw MandroidError.message("Wait for the current operation to finish before changing game controls.")
            }
            let hardwareChanged = previous.hardware != profile.hardware || previous.memoryMB != profile.memoryMB || previous.cpuCount != profile.cpuCount
            guard !hardwareChanged || (!isWorking && session.profileID != profile.id) else { throw MandroidError.message("Stop the device and wait for the current operation to finish before changing hardware settings.") }
            guard previous.hardware.dataDiskGB == profile.hardware.dataDiskGB || !storageLocked(previous) else {
                throw MandroidError.message("Data capacity can only be changed before the first boot. Create a new device to choose a different capacity.")
            }
            _ = try profile.validated()
            try ProfileStore(paths: paths).save(updated)
            profiles = updated
            if profile.id == selectedID {
                if !profile.gameControls.enabled { isEditingGameControls = false }
                videoView.configure(controls: profile.gameControls, editing: isEditingGameControls)
            }
            return true
        } catch { errorMessage = error.localizedDescription; return false }
    }

    func addDevice(name: String, flavor: SystemImageFlavor, version: AndroidVersion, automaticRoot: Bool, launchImmediately: Bool,
                   hardware: DeviceHardware = DeviceHardware(), memoryMB: Int? = nil, cpuCount: Int = 2, disableSecureFlag: Bool = true) {
        guard startupFailure == nil else { errorMessage = startupFailure; return }
        let device = DeviceProfile(name: name.trimmingCharacters(in: .whitespacesAndNewlines),
                                   memoryMB: memoryMB ?? (flavor == .googlePlay ? 4096 : 2048), cpuCount: cpuCount, rootEnabled: automaticRoot && flavor == .aosp,
                                   imageFlavor: flavor, androidVersion: version, automaticRoot: automaticRoot, disableSecureFlag: disableSecureFlag, hardware: hardware)
        do {
            _ = try device.validated()
            let updated = profiles + [device]
            try ProfileStore(paths: paths).save(updated)
            profiles = updated
            if session.state == .stopped { selectedID = device.id }
            showNewDevice = false
            if launchImmediately, session.state == .stopped {
                selectedID = device.id; pendingProvisionID = device.id
                perform(kind: .device) { try await self.provisionAndStart(id: device.id) }
            }
        } catch { errorMessage = error.localizedDescription }
    }

    func refreshRuntimes() {
        installedRuntimes = Set(RuntimeKey.all.filter { paths.isInstalled(for: $0.flavor, version: $0.version) })
    }

    func deleteDevice(_ profile: DeviceProfile) {
        perform(kind: .device) {
            if self.session.profileID == profile.id {
                try? await self.frida.stop(); await self.capturePolicy.stop(); await self.display.stop(); self.attachDisplay(); await self.session.stop()
            }
            self.profiles = try DeviceRemoval(paths: self.paths).remove(id: profile.id, activeDeviceID: self.session.profileID)
            if self.selectedID == profile.id { self.selectedID = self.profiles.first?.id }
            self.magiskProfiles.remove(profile.id)
            self.showInspector = false
            self.notice = "Deleted \(profile.name), including its Android data, root patches, and logs."
        }
    }
}
