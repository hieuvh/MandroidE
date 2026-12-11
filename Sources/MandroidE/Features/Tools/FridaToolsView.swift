import MandroidCore
import SwiftUI

struct FridaToolsView: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("frida-server", systemImage: "ant").font(.headline)
                Spacer()
                Text(model.frida.status).font(.caption).foregroundStyle(model.frida.state == .running ? .green : .secondary)
            }
            Text("Chạy bằng root trong Android. Phiên bản server phải trùng với Frida client trên Mac.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Phiên bản Frida").font(.caption).foregroundStyle(.secondary)
                    TextField("Tự khớp client hoặc dùng bản mới nhất", text: $model.fridaVersion)
                        .textFieldStyle(.roundedBorder).accessibilityLabel("Phiên bản Frida")
                        .disabled(model.isWorking || model.frida.state == .running)
                }
                Button("Dò client Mac") { model.detectFridaVersion() }.disabled(model.isWorking || model.frida.state == .running)
            }
            if model.selected?.androidVersion == .android12 {
                HStack {
                    Button("Dùng Frida 16.7.19 cho Android 12") { model.fridaVersion = "16.7.19" }
                        .disabled(model.isWorking || model.frida.state == .running)
                    Button("Sao chép mẫu Java") { model.copyAndroid12JavaTemplate() }
                }
                Text("Client/server 16.7.19: đặt Java.deoptimizeEverything() và hook bên trong Java.scheduleOnMainThread(). Khi bật ghi /system, lớp ghi phải được gắn trước zygote. Deoptimization có thể làm ứng dụng Android chạy chậm hơn.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if model.selected?.androidVersion == .android12L {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button("Dùng Frida 17.31.1") { model.fridaVersion = "17.31.1" }
                            .disabled(model.isWorking || model.frida.state == .running)
                        if model.selected?.imageFlavor == .googlePlay {
                            Button("Dùng Frida 16.7.19") { model.fridaVersion = "16.7.19" }
                                .disabled(model.isWorking || model.frida.state == .running)
                        }
                    }
                    Button("Sao chép mẫu Java API 32") { model.copyAndroid12LJavaTemplate() }
                }
                Text(model.selected?.imageFlavor == .googlePlay
                     ? "ARM64: dùng client/server 17.31.1 và mẫu Java API 32 sau khi tắt Zygisk, khởi động nguội lại. Python API cần bundle frida-java-bridge 7.1.0. Mẫu Java khớp phiên bản đang chọn; Frida 16.7.19 vẫn có Java đi kèm. Giữ shim và hook trong cùng agent; deoptimization có thể giảm hiệu năng."
                     : "ARM64: dùng mẫu Java API 32 cùng client/server 17.31.1. Mẫu kiểm tra layout ART, bổ sung deoptimization và chạy hook trên main thread. Giữ shim và hook trong cùng một agent; deoptimization có thể giảm hiệu năng. Python API cần bundle frida-java-bridge 7.1.0.")
                    .font(.caption).foregroundStyle(.secondary)
                if model.selected?.imageFlavor == .googlePlay, HostArchitecture.current == .arm64 {
                    Button("Tắt Zygisk và khởi động lại") { model.prepareFridaAPI32() }
                        .disabled(!model.selectedIsRunning || !model.session.magiskAvailable || model.isWorking)
                    Text("Zygisk mặc định của Magisk có thể gây crash ART trên ảnh Google Play API 32. Tùy chọn này tắt Zygisk và khởi động lại máy đang chọn; dữ liệu ứng dụng được giữ lại. Các module cần Zygisk sẽ ngừng hoạt động đến khi bạn bật lại trong Magisk và khởi động lại.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                if model.frida.state == .running {
                    Button("Dừng Frida") { model.stopFrida() }.disabled(model.isWorking)
                } else {
                    Button("Cài và chạy frida-server") {
                        model.startFrida()
                    }.disabled(!model.selectedIsRunning || model.isWorking)
                }
                if model.frida.state == .installing { ProgressView().controlSize(.small) }
                Spacer()
                if model.frida.clientCommand != nil {
                    Button("Sao chép lệnh kết nối") { model.copyFridaCommand() }
                }
            }
            if let command = model.frida.clientCommand {
                Text(command).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                Text("Server chỉ nghe trên loopback Android; kết nối từ Mac đi qua ADB. Khi tắt máy, Frida cũng dừng.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let error = model.frida.lastError {
                Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
            if let notice = model.notice { Text(notice).font(.caption).foregroundStyle(.secondary) }
        }.sectionSurface()
    }
}
