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
                Text("Thư viện thiết bị").font(.callout).foregroundStyle(.secondary)
            }
            ToolbarItem(placement: .automatic) {
                Button { model.revealData() } label: { Label("Thư mục dữ liệu", systemImage: "folder") }
                    .help("Mở thư mục dữ liệu MandroidE")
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
            .confirmationDialog("Xóa \(model.deviceToDelete?.name ?? "máy ảo")?", isPresented: Binding(
                get: { model.deviceToDelete != nil }, set: { if !$0 { model.deviceToDelete = nil } }
            ), titleVisibility: .visible) {
                if let profile = model.deviceToDelete {
                    Button("Xóa máy và toàn bộ dữ liệu riêng", role: .destructive) { model.deleteDevice(profile) }
                }
                Button("Hủy", role: .cancel) { model.deviceToDelete = nil }
            } message: {
                Text("Máy đang chạy sẽ được tắt. APK, tài khoản Google trong máy, dữ liệu Android, bản vá Magisk và nhật ký của máy sẽ bị xóa vĩnh viễn. Runtime và cache dùng chung được giữ cho các máy khác.")
            }
            .alert("Không thể hoàn tất thao tác", isPresented: Binding(
                get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } }
            )) {
                Button("Đóng", role: .cancel) { model.errorMessage = nil }
                if model.session.logURL != nil { Button("Xem nhật ký emulator") { model.revealEmulatorLog() } }
            } message: { Text(model.errorMessage ?? "") }
    }
}
