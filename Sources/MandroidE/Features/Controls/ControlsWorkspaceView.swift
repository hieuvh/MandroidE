import MandroidCore
import SwiftUI

struct ControlsWorkspaceView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SectionHeading(title: "Điều khiển game", subtitle: "Ánh xạ phím và chuột được lưu riêng cho từng máy.")
            GameControlsSettingsView(model: model, profile: profile).sectionSurface()
        }
    }
}
