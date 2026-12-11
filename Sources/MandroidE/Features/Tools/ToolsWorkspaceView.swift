import MandroidCore
import SwiftUI

struct ToolsWorkspaceView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SectionHeading(title: "Công cụ cho thiết bị", subtitle: "Các tác vụ Android và dữ liệu máy, tập trung theo mục đích.")
            QuickActionsView(model: model)
            RootToolsView(model: model, profile: profile)
            FridaToolsView(model: model)
            ArchiveActionsView(model: model, profile: profile)
            SessionLogView(model: model)
        }
    }
}
