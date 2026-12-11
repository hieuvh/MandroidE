import Testing
@testable import MandroidCore

@Suite("Device configuration rules")
struct ConfigurationPolicyTests {
    @Test func enablingAOSPSystemWritesRetainsDeviceIdentityAndHardware() throws {
        let original = DeviceProfile(name: "Existing AOSP", imageFlavor: .aosp)
        let changed = original.settingWritableSystem(true, magiskInstalled: false)
        #expect(changed.id == original.id)
        #expect(changed.hardware == original.hardware)
        #expect(changed.writableSystem && changed.rootEnabled)
        #expect(!changed.magiskEnabled)
        _ = try changed.validated()
    }
    @Test(arguments: [false, true]) func playSystemWritesUseInstalledMagiskWhenAvailable(installed: Bool) throws {
        let original = DeviceProfile(name: "Existing Play", imageFlavor: .googlePlay)
        let changed = original.settingWritableSystem(true, magiskInstalled: installed)
        #expect(changed.writableSystem && changed.automaticRoot)
        #expect(changed.magiskEnabled == installed)
        #expect(!changed.rootEnabled)
        #expect(changed.id == original.id && changed.androidVersion == original.androidVersion)
        _ = try changed.validated()
    }
    @Test func disablingSystemWritesPreservesExistingRootConfiguration() {
        let original = DeviceProfile(writableSystem: true, imageFlavor: .googlePlay, magiskEnabled: true, automaticRoot: true)
        let changed = original.settingWritableSystem(false, magiskInstalled: true)
        #expect(!changed.writableSystem)
        #expect(changed.magiskEnabled && changed.automaticRoot)
        #expect(changed.disableSecureFlag == original.disableSecureFlag)
    }
}
