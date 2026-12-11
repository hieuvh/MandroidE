import MandroidCore
import SwiftUI

struct DeviceSettingsView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SectionHeading(title: "Hardware and Display", subtitle: "Changes apply on the next boot.")
            if model.configurationLocked { InlineNotice(message: "Stop the device and wait for the current operation to finish before changing its configuration.", symbol: "lock") }
            HardwareSettingsView(model: model, profile: profile).id(profile.id).sectionSurface()
            VStack(alignment: .leading, spacing: 16) {
                SectionHeading(title: "Display")
                Picker("Display mode", selection: Binding(get: { profile.displayMode }, set: { model.setDisplayMode($0, for: profile) })) {
                    ForEach(EmulatorDisplayMode.allCases) { Text($0.title).tag($0) }
                }.disabled(model.configurationLocked)
                Text("Embedded mode lets you detach the display while the device is running. The Android Emulator window uses native rendering to reduce video streaming overhead.")
                    .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Picker("Video quality", selection: Binding(get: { profile.displayQuality }, set: { model.setDisplayQuality($0, for: profile) })) {
                    ForEach(DisplayQuality.allCases) { Text($0.title).tag($0) }
                }.disabled(model.configurationLocked || profile.displayMode == .nativeWindow)
                DisclosureGroup("Graphics Compatibility") {
                    Toggle("Use Software Rendering for GPU Compatibility", isOn: Binding(get: { profile.softwareGraphics }, set: { model.setSoftwareGraphics($0, for: profile) }))
                        .disabled(model.configurationLocked).padding(.top, 10)
                }
            }.sectionSurface()
        }
    }
}
