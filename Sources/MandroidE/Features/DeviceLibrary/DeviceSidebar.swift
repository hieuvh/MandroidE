import MandroidCore
import SwiftUI

struct DeviceSidebar: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Label("MandroidE", systemImage: "square.stack.3d.up")
                .font(.title3.weight(.semibold)).labelStyle(.titleAndIcon)
                .foregroundStyle(AppTheme.accent).padding(.horizontal, 20).padding(.vertical, 24)
            List(selection: $model.selectedID) {
                Section("Thiết bị của bạn") {
                    ForEach(model.profiles) { profile in
                        DeviceRow(profile: profile,
                                  status: model.session.profileID == profile.id ? model.session.state.label : profile.imageFlavor.title,
                                  active: model.session.profileID == profile.id)
                            .tag(profile.id)
                            .contextMenu { DeviceManagementMenu(model: model, profile: profile) }
                    }
                }
            }.listStyle(.sidebar).disabled(model.session.state != .stopped || model.isWorking)
                .onChange(of: model.selectedID) { _, _ in model.navigation.select(.overview, whileRunning: false) }
            VStack(alignment: .leading, spacing: 12) {
                Button { model.showNewDevice = true } label: {
                    Label("Thêm máy ảo", systemImage: "plus").frame(maxWidth: .infinity, alignment: .leading)
                }.disabled(model.isWorking)
                Button { model.chooseRestore() } label: {
                    Label("Khôi phục…", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity, alignment: .leading)
                }.disabled(!model.canManageArchives)
            }.buttonStyle(.borderless).padding(20)
            Divider()
            Label(HostArchitecture.current.displayName, systemImage: "cpu")
                .font(.caption).foregroundStyle(.secondary).padding(20)
        }
    }
}

struct DeviceRow: View {
    let profile: DeviceProfile
    let status: String
    let active: Bool
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "iphone.gen3").font(.title3).foregroundStyle(AppTheme.accent).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                Text(profile.name).lineLimit(1)
                Text("\(profile.androidVersion.title) · \(status)").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
            if active { Image(systemName: "circle.fill").font(.system(size: 6)).foregroundStyle(AppTheme.accent).accessibilityHidden(true) }
        }.padding(.vertical, 7).accessibilityElement(children: .combine)
    }
}

struct DeviceManagementMenu: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        Button("Sao lưu máy…", systemImage: "externaldrive.badge.plus") { model.chooseBackup(profile) }.disabled(!model.canArchive(profile))
        Button("Nhân bản máy…", systemImage: "doc.on.doc") { model.deviceToClone = profile }.disabled(!model.canArchive(profile))
        Button("Khôi phục từ bản sao lưu…", systemImage: "arrow.counterclockwise") { model.chooseRestore() }.disabled(!model.canManageArchives)
        Divider()
        Button("Xóa máy ảo và dữ liệu…", systemImage: "trash", role: .destructive) { model.deviceToDelete = profile }.disabled(model.isWorking)
    }
}

#Preview { DeviceRow(profile: DeviceProfile(name: "Pixel · Android 15"), status: "Đã tắt", active: false).padding().frame(width: 240) }
