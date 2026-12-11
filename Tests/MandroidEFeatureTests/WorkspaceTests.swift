import MandroidCore
import Testing
@testable import MandroidE

@Suite("Workspace navigation") @MainActor
struct WorkspaceTests {
    @Test func stoppedDeviceUsesFullPageSections() {
        let navigation = WorkspaceNavigation()
        navigation.select(.configuration, whileRunning: false)
        #expect(navigation.section == .configuration)
        #expect(!navigation.inspectorPresented)
    }
    @Test func runningDeviceOpensToolsAlongsidePlayer() {
        let navigation = WorkspaceNavigation()
        navigation.select(.tools, whileRunning: true)
        #expect(navigation.section == .tools && navigation.inspectorPresented)
        navigation.select(.controls, whileRunning: true)
        #expect(navigation.section == .controls && navigation.inspectorPresented)
        navigation.closeInspector()
        #expect(navigation.section == .overview && !navigation.inspectorPresented)
    }
    @Test func stoppingDeviceKeepsTheSelectedConfigurationPage() {
        let navigation = WorkspaceNavigation()
        navigation.select(.configuration, whileRunning: true)
        navigation.sessionStopped()
        #expect(navigation.section == .configuration)
        #expect(!navigation.inspectorPresented)
    }
}

@Suite("Device creation draft")
struct DeviceCreationDraftTests {
    @Test func defaultHardwareMatchesTheDisplayedPreset() {
        let draft = DeviceCreationDraft()
        #expect(draft.preset == .fullHDPhone)
        #expect(draft.validationMessage == nil)
        #expect(draft.automaticRoot && draft.disableSecureFlag)
    }
    @Test func versionAndImageChangesKeepNamesConsistentWithoutReplacingCustomNames() {
        var draft = DeviceCreationDraft()
        draft.version = .android12
        #expect(draft.name == "Android 12 Google Play")
        draft.flavor = .aosp
        #expect(draft.name == "Android 12 AOSP")
        draft.name = "My test device"
        draft.version = .android15
        draft.flavor = .googlePlay
        #expect(draft.name == "My test device")
    }
    @Test(arguments: DevicePreset.allCases.filter { $0 != .custom })
    func selectingPresetUpdatesTheEntireConfiguration(preset: DevicePreset) {
        var draft = DeviceCreationDraft()
        draft.selectPreset(preset)
        #expect(draft.preset == preset)
        #expect(draft.profile.hardware == preset.hardware)
        #expect(draft.validationMessage == nil)
    }
    @Test func invalidHardwareCannotBeSubmittedAndWhitespaceNamesAreRejected() {
        var draft = DeviceCreationDraft()
        draft.hardware.width = 1081
        #expect(draft.validationMessage != nil)
        draft.selectPreset(.fullHDPhone)
        draft.name = "  \n  "
        #expect(draft.validationMessage != nil)
    }
}
