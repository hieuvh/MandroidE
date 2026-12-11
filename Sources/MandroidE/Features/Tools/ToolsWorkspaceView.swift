import MandroidCore
import SwiftUI

struct ToolsWorkspaceView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            SectionHeading(title: "Device Tools", subtitle: "Manage Android tools and device data in one place.")
            QuickActionsView(model: model)
            RootToolsView(model: model, profile: profile)
            FridaToolsView(model: model)
            ArchiveActionsView(model: model, profile: profile)
            SessionLogView(model: model)
        }
    }
}
