import MandroidCore
import SwiftUI

struct NewDeviceView: View {
    @Bindable var model: AppModel
    @State private var draft = DeviceCreationDraft()
    @State private var customHardware = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SheetHeader(title: "Máy ảo mới", subtitle: "Chọn một cấu hình. Mỗi máy có dữ liệu ứng dụng riêng.")
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Tên máy").font(.callout.weight(.medium))
                        TextField("Tên máy", text: $draft.name).textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Tên máy ảo")
                            .onSubmit(create)
                    }
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Android").font(.callout.weight(.medium))
                            Picker("Phiên bản Android", selection: $draft.version) {
                                ForEach(AndroidVersion.allCases.reversed()) { Text("\($0.title) · API \($0.rawValue)").tag($0) }
                            }.labelsHidden()
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Loại ảnh").font(.callout.weight(.medium))
                            Picker("Loại ảnh Android", selection: $draft.flavor) {
                                Text("Google Play").tag(SystemImageFlavor.googlePlay)
                                Text("AOSP").tag(SystemImageFlavor.aosp)
                            }.labelsHidden()
                        }
                    }
                    Text(draft.flavor == .googlePlay ? "Có Play Store và Play Services. Hỗ trợ root qua Magisk." : "Hỗ trợ ADB root và ghi /system. Không có dịch vụ Google.")
                        .font(.caption).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Mẫu thiết bị").font(.callout.weight(.medium))
                        Picker("Mẫu thiết bị", selection: Binding(get: { draft.preset }, set: { preset in
                            draft.selectPreset(preset)
                            if preset == .custom { customHardware = true }
                        })) {
                            ForEach(DevicePreset.allCases) { Text($0.title).tag($0) }
                        }.labelsHidden()
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { hardwareSummary }
                        VStack(alignment: .leading, spacing: 8) { hardwareSummary }
                    }
                    DisclosureGroup("Tùy chỉnh phần cứng", isExpanded: $customHardware) {
                        DeviceConfigurationFields(hardware: $draft.hardware, memoryMB: $draft.memoryMB, cpuCount: $draft.cpuCount, showsPreset: false)
                            .padding(.top, 12)
                    }
                    Divider()
                    Toggle("Tạo và root tự động", isOn: $draft.automaticRoot)
                    Text(draft.automaticRoot
                         ? (draft.flavor == .googlePlay ? "Cài Magisk \(MagiskRelease.compatible(with: draft.version).version), khởi động lại và xác minh root. Lần đầu cần cấp quyền cho Shell trong Android." : "Bật và xác minh ADB root UID 0 khi khởi động.")
                         : "Tạo máy với ảnh Android gốc, chưa bật root.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    DisclosureGroup("Chụp nội dung được bảo vệ") {
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle("Tắt FLAG_SECURE trong máy ảo", isOn: $draft.disableSecureFlag)
                            Text("Cần root UID 0. Nội dung bảo vệ, kể cả màn hình xác thực, có thể xuất hiện trong ảnh chụp và video.").font(.caption).foregroundStyle(.secondary)
                        }.padding(.top, 10)
                    }
                    Toggle("Cài runtime còn thiếu và khởi động ngay", isOn: $draft.launchImmediately).disabled(model.session.state != .stopped)
                    if model.session.state != .stopped { InlineNotice(message: "Tắt máy đang chạy rồi khởi động máy mới để thực hiện thiết lập.") }
                    if let validation = draft.validationMessage { InlineNotice(message: validation, symbol: "exclamationmark.triangle") }
                }.padding(.trailing, 4)
            }
            HStack {
                Spacer()
                Button("Hủy") { model.showNewDevice = false }.keyboardShortcut(.cancelAction)
                Button("Tạo máy ảo", action: create).buttonStyle(PrimaryActionStyle()).keyboardShortcut(.defaultAction)
                    .disabled(draft.validationMessage != nil || model.isWorking)
            }
        }.padding(28).frame(width: 600, height: 720).tint(AppTheme.accent)
            .onAppear { if model.session.state != .stopped { draft.launchImmediately = false } }
    }
    private var hardwareSummary: some View {
        Group {
            StatusBadge(title: "\(ByteCountFormatter.string(fromByteCount: Int64(draft.memoryMB) * 1_048_576, countStyle: .memory)) RAM", symbol: "memorychip")
            StatusBadge(title: "\(draft.cpuCount) CPU", symbol: "cpu")
            StatusBadge(title: "\(draft.hardware.width) × \(draft.hardware.height)", symbol: "display")
            StatusBadge(title: "\(draft.hardware.dataDiskGB) GB", symbol: "internaldrive")
        }
    }
    private func create() {
        guard draft.validationMessage == nil, !model.isWorking else { return }
        model.addDevice(name: draft.name, flavor: draft.flavor, version: draft.version,
                        automaticRoot: draft.automaticRoot, launchImmediately: draft.launchImmediately,
                        hardware: draft.hardware, memoryMB: draft.memoryMB, cpuCount: draft.cpuCount,
                        disableSecureFlag: draft.disableSecureFlag)
    }
}
