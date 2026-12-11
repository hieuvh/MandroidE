import MandroidCore
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let mandroideBackup = UTType(exportedAs: "app.mandroide.backup", conformingTo: .package)
}

struct PendingDeviceRestore: Identifiable {
    let id = UUID()
    let url: URL
    let manifest: DeviceBackupManifest
}

struct CloneDeviceView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    @State private var name: String
    init(model: AppModel, profile: DeviceProfile) {
        self.model = model; self.profile = profile
        _name = State(initialValue: String((profile.name + " (bản sao)").prefix(80)))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Nhân bản máy ảo").font(.title2.bold())
            Text("Sao chép ứng dụng, tài khoản, dữ liệu Android và bản vá Magisk từ \(profile.name). Máy mới có dữ liệu riêng, độc lập với máy gốc.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Tên máy mới").font(.callout.weight(.medium))
            TextField("Tên máy mới", text: $name).textFieldStyle(.roundedBorder).accessibilityLabel("Tên máy mới")
            HStack {
                Spacer()
                Button("Hủy") { model.deviceToClone = nil }.keyboardShortcut(.cancelAction)
                Button("Nhân bản") { model.cloneDevice(profile, name: name) }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(!validName || !model.canManageArchives)
            }
        }.padding(28).frame(width: 540)
    }
    private var validName: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 80 && !name.contains(where: \.isNewline) }
}

struct RestoreDeviceView: View {
    @Bindable var model: AppModel
    let pending: PendingDeviceRestore
    @State private var name: String
    @State private var replaceSelected = false
    @State private var confirmReplacement = false
    init(model: AppModel, pending: PendingDeviceRestore) {
        self.model = model; self.pending = pending
        _name = State(initialValue: String((pending.manifest.profile.name + " (khôi phục)").prefix(80)))
    }
    private var compatibleTarget: DeviceProfile? {
        guard let selected = model.selected, selected.androidVersion == pending.manifest.profile.androidVersion,
              selected.imageFlavor == pending.manifest.profile.imageFlavor else { return nil }
        return selected
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Khôi phục máy ảo").font(.title2.bold())
            VStack(alignment: .leading, spacing: 8) {
                Text(pending.manifest.profile.name).font(.headline)
                Text("\(pending.manifest.profile.androidVersion.title) · \(pending.manifest.profile.imageFlavor.title) · \(pending.manifest.architecture)")
                Text("Sao lưu: \(pending.manifest.createdAt.formatted(date: .abbreviated, time: .shortened))")
                Text("Dung lượng logic: \(ByteCountFormatter.string(fromByteCount: pending.manifest.totalBytes, countStyle: .file))")
            }.font(.callout)
            Text("Tạo máy mới từ bản sao lưu. Cần đúng kiến trúc và system image revision \(pending.manifest.systemImage.revision) đã cài trên Mac; runtime được dùng chung.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle("Thay dữ liệu máy đang chọn: \(compatibleTarget?.name ?? "không có máy phù hợp")", isOn: $replaceSelected)
                .disabled(compatibleTarget == nil)
                .onChange(of: replaceSelected) { _, replace in
                    name = String((replace ? compatibleTarget?.name ?? pending.manifest.profile.name : pending.manifest.profile.name + " (khôi phục)").prefix(80))
                }
            Text("Tên máy sau khi khôi phục").font(.callout.weight(.medium))
            TextField("Tên máy sau khi khôi phục", text: $name).textFieldStyle(.roundedBorder).accessibilityLabel("Tên máy sau khi khôi phục")
            HStack {
                Spacer()
                Button("Hủy") { model.pendingRestore = nil }.keyboardShortcut(.cancelAction)
                Button(replaceSelected ? "Thay dữ liệu…" : "Khôi phục thành máy mới") {
                    if replaceSelected { confirmReplacement = true } else { restore() }
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(!model.canManageArchives || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80 || name.contains(where: \.isNewline))
            }
        }.padding(28).frame(width: 610)
            .confirmationDialog("Thay dữ liệu \(compatibleTarget?.name ?? "máy đã chọn")?", isPresented: $confirmReplacement, titleVisibility: .visible) {
                Button("Thay toàn bộ dữ liệu máy", role: .destructive) { restore() }
                Button("Hủy", role: .cancel) {}
            } message: {
                Text("Ứng dụng, tài khoản, dữ liệu Android, cấu hình và bản vá Magisk của máy này sẽ được thay bằng bản sao lưu. Bản sao lưu, runtime và các máy khác được giữ nguyên.")
            }
    }
    private func restore() {
        guard !replaceSelected || compatibleTarget != nil else { return }
        model.restoreDevice(pending, name: name, replacingID: replaceSelected ? compatibleTarget?.id : nil)
    }
}
