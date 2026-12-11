import MandroidCore
import SwiftUI

struct RootToolsView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeading(title: "Root và hệ thống")
            StatusBadge(title: rootStatus, symbol: model.session.rootActive == true ? "checkmark.shield" : "shield",
                        tone: model.session.rootActive == true ? .success : .neutral)
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Tắt FLAG_SECURE trong máy ảo", isOn: Binding(get: { profile.disableSecureFlag }, set: { value in
                    var changed = profile; changed.disableSecureFlag = value; model.update(changed)
                })).disabled(model.configurationLocked)
                Text("Mặc định bật tùy chọn này. Cần root UID 0; áp dụng khi khởi động. Nội dung bảo vệ, kể cả màn hình xác thực, có thể xuất hiện trong ảnh chụp và video.")
                    .font(.caption).foregroundStyle(.secondary)
                if model.selectedIsRunning {
                    Text(model.capturePolicy.status).font(.caption).foregroundStyle(model.capturePolicy.isActive ? .green : .secondary)
                }
            }
            Divider()
            if profile.imageFlavor == .googlePlay {
                magiskControls(profile)
            } else {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Label("Root qua ADB", systemImage: "terminal").font(.callout.weight(.medium))
                    Text(profile.imageFlavor.supportsRoot
                         ? "Quyền quản trị bên trong Android. Có thể đổi khi máy đang chạy."
                         : "Google Play dùng Magisk su; adb root trực tiếp dành cho AOSP.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.session.rootBusy { ProgressView().controlSize(.small) }
                if model.selectedIsRunning && profile.imageFlavor.supportsRoot {
                    Text(model.session.rootActive.map { $0 ? "UID 0" : "UID 2000" } ?? "Chưa xác minh")
                        .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                }
                Toggle("Root qua ADB", isOn: Binding(
                    get: { model.selectedIsRunning ? model.session.rootActive == true : profile.rootEnabled },
                    set: { model.toggleRoot($0) }
                )).labelsHidden().toggleStyle(.switch).disabled(model.isWorking || !profile.imageFlavor.supportsRoot)
            }
            }
            VStack(alignment: .leading, spacing: 5) {
                Toggle("Cho phép ghi /system", isOn: Binding(
                    get: { profile.writableSystem }, set: { value in
                        model.setWritableSystem(value, for: profile)
                    }
                )).font(.caption).disabled(model.configurationLocked)
                Text("Android 12–15, cả Google Play + Magisk và AOSP. Ghi bằng root vào lớp riêng tối đa 512 MB, lưu cùng dữ liệu máy. Tắt tùy chọn rồi khởi động lại để dùng hệ thống gốc.")
                    .font(.caption).foregroundStyle(.secondary)
                if model.selectedIsRunning && model.session.systemWritable {
                    Label("/system đã xác minh ghi được", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundStyle(.green)
                }
            }
        }.sectionSurface()
    }
    private var rootStatus: String {
        if model.selectedIsRunning {
            if let root = model.session.rootActive { return root ? "Root đã xác minh · UID 0" : "Shell thường · UID 2000" }
            return "Chưa xác minh quyền shell"
        }
        if profile.magiskEnabled { return "Magisk đã cấu hình · Máy đã tắt" }
        if profile.rootEnabled || profile.automaticRoot { return "Đã chọn root tự động · Máy đã tắt" }
        return "Chưa bật root"
    }
    private func magiskControls(_ profile: DeviceProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Google Play + Magisk", systemImage: "lock.open").font(.callout.weight(.medium))
                Spacer()
                if model.session.rootBusy { ProgressView().controlSize(.small) }
                if model.selectedIsRunning && profile.magiskEnabled {
                    Text(model.session.rootActive == true ? "su · UID 0" : "su · chưa xác minh")
                        .font(.system(.caption, design: .monospaced)).foregroundStyle(model.session.rootActive == true ? AppTheme.accent : .secondary)
                }
            }
            Text("Giữ Play Store và Play Services, chạy lệnh root bằng ADB su. adb root của ảnh Google Play vẫn bị khóa.")
                .font(.caption).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Khởi động với Magisk", isOn: Binding(
                    get: { profile.magiskEnabled }, set: { model.toggleMagisk($0) }
                )).toggleStyle(.switch).disabled(model.configurationLocked || (!model.selectedHasMagisk && !profile.magiskEnabled))
                Button(model.selectedHasMagisk ? "Cài lại Magisk" : "Cài Magisk \(MagiskRelease.compatible(with: profile.androidVersion).version)") { model.installMagisk() }
                    .disabled(!model.selectedIsRunning || model.isWorking || profile.magiskEnabled)
            }
            Text(model.selectedHasMagisk
                 ? "Tắt máy để đổi chế độ. Tắt Magisk sẽ dùng lại ramdisk Google Play gốc."
                 : "Khởi động máy với Magisk tắt rồi cài. Tải 13 MB từ nguồn Magisk chính thức; máy sẽ khởi động lại.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

}
