import MandroidCore
import SwiftUI

struct QuickActionsView: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Công cụ nhanh").font(.headline)
                Spacer()
                Text("Kéo thả APK vào đây").font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125))], spacing: 10) {
                if model.selected?.imageFlavor == .googlePlay {
                    action("Play Store", icon: "bag", handler: model.openPlayStore)
                }
                action("Cài APK", icon: "shippingbox", handler: model.chooseAPK)
                action("ADB shell", icon: "terminal", handler: model.openShell)
                action("Chụp màn hình", icon: "camera", handler: model.saveScreenshot)
            }
            if model.selected?.magiskEnabled == true {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 125))], spacing: 10) {
                    action("Mở Magisk", icon: "lock.open", handler: model.openMagisk)
                    action("Xác minh root", icon: "checkmark.shield", handler: model.verifyMagiskRoot)
                    Button { model.openRootShell() } label: {
                        Label("Root shell", systemImage: "terminal.fill").frame(maxWidth: .infinity).padding(.vertical, 10)
                    }.disabled(!model.selectedIsRunning || model.isWorking || model.session.rootActive != true)
                }
                Text("Nếu Magisk hỏi quyền cho Shell trên Android, chọn Grant; sau đó trạng thái phải hiển thị su · UID 0.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("Lần đầu dùng: nếu Magisk hiện “Requires Additional Setup”, chọn OK và đợi Android khởi động lại. Sau đó chọn Kết nối lại và xác minh root.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125))], spacing: 10) {
                Button { model.key(4) } label: { Label("Quay lại", systemImage: "chevron.left") }
                Button { model.key(3) } label: { Label("Home", systemImage: "house") }
                Button { model.key(187) } label: { Label("Đa nhiệm", systemImage: "square.on.square") }
                Button("Kiểm tra /system") { model.remountSystem() }
                    .disabled(model.session.rootActive != true || model.selected?.writableSystem != true)
            }.disabled(!model.selectedIsRunning || model.isWorking)
            Text(model.selectedIsRunning ? model.session.serial ?? "" : "Khởi động máy để sử dụng các công cụ.")
                .font(AppTheme.TypeStyle.mono).foregroundStyle(.secondary)
            if model.selected?.imageFlavor == .googlePlay {
                Label(model.selectedIsRunning && model.session.googleServicesReady
                      ? "Đã xác minh Play Store, Play Services và Google Services Framework."
                      : "Có sẵn Google Play Store, Google Play Services và Google Services Framework.",
                      systemImage: model.selectedIsRunning && model.session.googleServicesReady ? "checkmark.seal" : "bag")
                    .font(.caption).foregroundStyle(model.session.googleServicesReady ? AppTheme.accent : .secondary)
                Text("Đăng nhập tài khoản Google trong cửa sổ Android để tải ứng dụng từ Play Store.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(model.selected?.imageFlavor == .aosp
                 ? "AOSP không có Play Store / Google Play Services. Màn hình Android hiển thị ngay trong MandroidE."
                 : "Màn hình Android và các thao tác chuột, bàn phím nằm ngay trong MandroidE.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
        .sectionSurface()
        .dropDestination(for: URL.self) { urls, _ in
            guard urls.count == 1, let file = urls.first, file.pathExtension.lowercased() == "apk",
                  model.selectedIsRunning, !model.isWorking else { return false }
            model.installAPK(file); return true
        }
    }
    private func action(_ title: String, icon: String, handler: @escaping () -> Void) -> some View {
        Button(action: handler) {
            Label(title, systemImage: icon).frame(maxWidth: .infinity).padding(.vertical, 10)
        }.disabled(!model.selectedIsRunning || model.isWorking)
    }
}
