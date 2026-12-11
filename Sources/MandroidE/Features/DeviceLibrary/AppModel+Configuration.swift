import MandroidCore

extension AppModel {
    func setDisplayMode(_ mode: EmulatorDisplayMode, for profile: DeviceProfile) {
        var changed = profile; changed.displayMode = mode; update(changed)
    }
    func setDisplayQuality(_ quality: DisplayQuality, for profile: DeviceProfile) {
        var changed = profile; changed.displayQuality = quality; update(changed)
    }
    func setSoftwareGraphics(_ enabled: Bool, for profile: DeviceProfile) {
        var changed = profile; changed.softwareGraphics = enabled; update(changed)
    }
    func setWritableSystem(_ enabled: Bool, for profile: DeviceProfile) {
        guard !configurationLocked else { return }
        update(profile.settingWritableSystem(enabled, magiskInstalled: selectedHasMagisk))
    }
}
