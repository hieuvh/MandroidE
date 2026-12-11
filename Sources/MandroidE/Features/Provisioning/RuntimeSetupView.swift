import MandroidCore
import SwiftUI

struct RuntimeSetupView: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Set Up Android", subtitle: "Download once from Google. No Android Studio, Java, or Homebrew required.")
            Label("Requires at least \(model.selected?.imageFlavor.minimumFreeGB ?? 12) GB of free space", systemImage: "internaldrive")
                .font(.callout).foregroundStyle(.secondary)
            if model.installProgress == nil {
                Button { model.prepareRuntime() } label: {
                    Label(model.isWorking ? "Checking…" : "Set Up Android", systemImage: "arrow.down.circle")
                }.buttonStyle(PrimaryActionStyle()).disabled(model.isWorking || model.session.state != .stopped)
            }
            if model.session.state != .stopped { Text("Stop the device before installing another runtime.").font(.caption).foregroundStyle(.secondary) }
        }.sectionSurface()
    }
}
