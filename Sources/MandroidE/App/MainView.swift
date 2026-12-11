import MandroidCore
import SwiftUI

struct MainView: View {
    @Bindable var model: AppModel
    var body: some View {
        NavigationSplitView {
            DeviceSidebar(model: model)
                .navigationSplitViewColumnWidth(min: 210, ideal: 234, max: 280)
        } detail: {
            DeviceWorkspaceView(model: model)
        }
        .tint(AppTheme.accent)
        .toolbar {
            ToolbarItem(placement: .navigation) {
                Text("Device Library").font(.callout).foregroundStyle(.secondary)
            }
            ToolbarItem(placement: .automatic) {
                Button { model.revealData() } label: { Label("Data Folder", systemImage: "folder") }
                    .help("Open the MandroidE data folder")
            }
        }
        .modifier(AppPresentations(model: model))
        .onOpenURL { model.prepareRestore($0) }
        .onChange(of: model.session.state) { _, state in
            if state == .stopped {
                model.navigation.sessionStopped()
                Task { await model.stopDisplayIfNeeded() }
            } else if !model.isDisplayDetached {
                model.navigation.select(model.navigation.section, whileRunning: true)
            }
        }
    }
}

private struct AppPresentations: ViewModifier {
    @Bindable var model: AppModel
    func body(content: Content) -> some View {
        content
            .sheet(isPresented: $model.showLicenses) {
                if let plan = model.pendingPlan { LicenseView(plan: plan, model: model) }
            }
            .sheet(isPresented: $model.showNewDevice) { NewDeviceView(model: model) }
            .sheet(item: $model.deviceToClone) { CloneDeviceView(model: model, profile: $0) }
            .sheet(item: $model.pendingRestore) { RestoreDeviceView(model: model, pending: $0) }
            .confirmationDialog("Delete \(model.deviceToDelete?.name ?? "device")?", isPresented: Binding(
                get: { model.deviceToDelete != nil }, set: { if !$0 { model.deviceToDelete = nil } }
            ), titleVisibility: .visible) {
                if let profile = model.deviceToDelete {
                    Button("Delete Device and All Its Data", role: .destructive) { model.deleteDevice(profile) }
                }
                Button("Cancel", role: .cancel) { model.deviceToDelete = nil }
            } message: {
                Text("The running device will be stopped. Its installed apps, Google accounts, Android data, Magisk patches, and logs will be permanently deleted. Shared runtimes and caches are kept for other devices.")
            }
            .alert("Unable to Complete Operation", isPresented: Binding(
                get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button("Close", role: .cancel) { model.errorMessage = nil }
                if model.session.logURL != nil { Button("View Emulator Log") { model.revealEmulatorLog() } }
            } message: { Text(model.errorMessage ?? "") }
    }
}
