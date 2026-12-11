import MandroidCore
import SwiftUI

struct DeviceOverviewView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if !model.runtimeReady { RuntimeSetupView(model: model) }
            HStack(spacing: 26) {
                Image(systemName: "iphone.gen3").font(.system(size: 64, weight: .light))
                    .foregroundStyle(AppTheme.accent).frame(width: 84, height: 140).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.isDisplayDetached ? "Android đang ở cửa sổ riêng" : "Mở Android. Bắt đầu công việc.").font(.title2.weight(.semibold))
                    Text(model.isDisplayDetached
                         ? "Máy ảo tiếp tục chạy cùng dữ liệu và phiên làm việc hiện tại."
                         : "\(profile.imageFlavor == .googlePlay ? "Google Play và ứng dụng của bạn" : "Ứng dụng và công cụ Android") trong một không gian riêng.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if model.isDisplayDetached {
                        ViewThatFits(in: .horizontal) {
                            HStack { detachedActions }
                            VStack(alignment: .leading) { detachedActions }
                        }
                    } else {
                        Button { model.start() } label: { Label("Khởi động", systemImage: "play.fill") }
                            .buttonStyle(PrimaryActionStyle())
                            .disabled(!model.runtimeReady || model.isWorking || model.session.state != .stopped)
                            .help(model.runtimeReady ? "Khởi động máy ảo đã chọn · ⌘R" : "Thiết lập Android trước khi khởi động")
                    }
                }
                Spacer(minLength: 0)
            }.sectionSurface()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)], alignment: .leading, spacing: 16) {
                spec("Phiên bản", profile.androidVersion.title)
                spec("Bộ nhớ", "\(ByteCountFormatter.string(fromByteCount: Int64(profile.memoryMB) * 1_048_576, countStyle: .memory)) RAM")
                spec("Bộ xử lý", "\(profile.cpuCount) CPU")
                spec("Lưu trữ tối đa", "\(profile.hardware.dataDiskGB) GB")
            }.padding(.vertical, 4)
            Divider()
            HStack {
                SectionHeading(title: "Thiết lập theo cách của bạn")
                Spacer()
                Button("Xem cấu hình →") { model.navigate(to: .configuration) }.buttonStyle(.link)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220))], spacing: 12) {
                ShortcutCard(title: "Điều khiển game", subtitle: "Ánh xạ phím và chuột theo từng trò chơi.", symbol: "gamecontroller") { model.navigate(to: .controls) }
                ShortcutCard(title: "Công cụ Android", subtitle: "ADB, root, Frida và sao lưu trong cùng một nơi.", symbol: "terminal") { model.navigate(to: .tools) }
            }
            HStack {
                Label("Dữ liệu được lưu riêng cho từng máy.", systemImage: "checkmark.shield").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Nhật ký phiên →") { model.showLog = true; model.navigate(to: .tools) }.buttonStyle(.link).font(.caption)
            }
            if profile.imageFlavor == .aosp {
                HStack {
                    Text("Muốn dùng Play Store? Tạo thêm máy Google Play với dữ liệu độc lập.").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Thêm máy Google Play") { model.showNewDevice = true }.disabled(model.isWorking)
                }
            }
        }
    }
    private var detachedActions: some View {
        Group {
            Button("Hiện cửa sổ Android") { model.detachDisplay() }.buttonStyle(PrimaryActionStyle())
            Button("Gắn lại") { model.attachDisplay() }
        }
    }
    private func spec(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.medium))
        }.accessibilityElement(children: .combine)
    }
}
