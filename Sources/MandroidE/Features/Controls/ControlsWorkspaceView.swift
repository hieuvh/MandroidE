import MandroidCore
import SwiftUI

struct ControlsWorkspaceView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeading(title: "Game Controls", subtitle: "Keyboard and mouse mappings are saved separately for each device.")
            GameControlsSettingsView(model: model, profile: profile).sectionSurface()
        }
    }
}
