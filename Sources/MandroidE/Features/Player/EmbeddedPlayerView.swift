import MandroidCore
import SwiftUI

struct EmbeddedPlayerView: View {
    @Bindable var model: AppModel
    private let accent = AppTheme.accent
    private var ready: Bool { model.display.state == .streaming }
    private var running: Bool { model.selectedIsRunning }
    private var native: Bool { model.activeDisplayMode == .nativeWindow }
    private var displayHint: String {
        if model.isPointerCaptured { return "Chuột FPS đã khóa · Di chuột để xoay camera · Trái: bắn · Phải: ngắm · Esc / F9: mở khóa" }
        if running, model.selected?.disableSecureFlag == true, !model.capturePolicy.isActive {
            return model.capturePolicy.status
        }
        return native ? "Hiển thị trực tiếp bằng Android Emulator" : "Nhấp để chạm · Kéo để vuốt · ⌘V để dán"
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                Circle().fill(ready ? accent : .orange).frame(width: 7, height: 7)
                if model.isDisplayDetached { Text(model.selected?.name ?? "Android").font(.headline).lineLimit(1) }
                if !model.isDisplayDetached && !model.showInspector { Text(model.session.state.label).font(.caption).foregroundStyle(.secondary) }
                Spacer()
                if !native {
                    Button { model.toggleGameControls() } label: {
                        Image(systemName: model.selected?.gameControls.enabled == true ? "gamecontroller.fill" : "gamecontroller")
                    }.help("Bật/tắt ánh xạ phím game · F8 / ⌘⇧G").accessibilityLabel("Bật/tắt ánh xạ phím game").disabled(!ready || model.isWorking)
                    if model.selected?.gameControls.enabled == true {
                        Button { model.togglePointerCapture() } label: {
                            Image(systemName: model.isPointerCaptured ? "viewfinder.circle.fill" : "viewfinder.circle")
                        }.help("Khóa/mở chuột FPS · F9 / Fn-F9 · Escape để thoát")
                            .accessibilityLabel(model.isPointerCaptured ? "Mở khóa chuột FPS" : "Khóa chuột FPS")
                            .disabled(!model.isPointerCaptured && !model.canCapturePointer)
                        Button(model.isEditingGameControls ? "Xong" : "Sắp xếp") { model.editGameControls(!model.isEditingGameControls) }
                            .disabled(!ready || model.isWorking)
                    }
                    Button {
                        if model.isDisplayDetached { model.attachDisplay() } else { model.detachDisplay() }
                    } label: {
                        Label(model.isDisplayDetached ? "Gắn lại" : "Tách màn hình", systemImage: model.isDisplayDetached ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    }.labelStyle(.iconOnly).fixedSize().help(model.isDisplayDetached ? "Đưa màn hình Android về cửa sổ chính" : "Mở màn hình Android trong cửa sổ riêng, không khởi động lại máy")
                }
                if model.session.rootActive == true {
                    if model.isDisplayDetached || model.showInspector {
                        Image(systemName: "lock.open").foregroundStyle(accent).help("Root đã xác minh · UID 0")
                    } else {
                        Label(model.session.magiskAvailable ? "Magisk · UID 0" : "ADB · UID 0", systemImage: "lock.open")
                            .font(.caption).foregroundStyle(accent)
                    }
                }
                Button {
                    if model.session.state == .starting { model.cancel() } else { model.stop() }
                } label: {
                    Label(model.session.state == .starting ? "Hủy" : "Tắt máy", systemImage: "power")
                }.labelStyle(.iconOnly).fixedSize().help("Tắt máy ảo và lưu dữ liệu Android").disabled(model.isWorking && model.session.state != .starting)
            }.padding(.horizontal, 20).padding(.vertical, 14)
            Divider()
            HStack(spacing: 0) {
                ZStack {
                    Color.black
                    if native {
                        VStack(spacing: 16) {
                            Image(systemName: "macwindow.on.rectangle").font(.system(size: 42))
                            Text("Android đang ở cửa sổ riêng").font(.title3)
                            Text("Dùng chuột và bàn phím trực tiếp trong Android Emulator.\nChế độ này không cần mã hóa và truyền video về MandroidE.")
                                .multilineTextAlignment(.center).foregroundStyle(.secondary)
                            Text("Muốn đổi chế độ hiển thị, tắt máy rồi mở Cấu hình.").font(.caption).foregroundStyle(.secondary)
                        }.padding(32)
                    } else {
                    AndroidScreenView(view: model.videoView)
                    if ready { GameControlsOverlay(model: model) }
                    if model.isPointerCaptured {
                        VStack(spacing: 0) {
                            Text("CHUỘT FPS ĐÃ KHÓA · Esc / F9 để mở")
                                .font(.caption2.weight(.semibold)).padding(8).background(.ultraThinMaterial, in: Capsule()).padding(12)
                            Spacer()
                        }.allowsHitTesting(false)
                    }
                    if model.display.state == .failed || model.videoRenderError != nil {
                        VStack(spacing: 14) {
                            Image(systemName: "display.trianglebadge.exclamationmark").font(.largeTitle)
                            Text(model.videoRenderError ?? model.display.lastError ?? "Mất kết nối màn hình.")
                                .font(.callout).multilineTextAlignment(.center).frame(maxWidth: 390)
                            Button("Kết nối lại") { model.reconnectDisplay() }.disabled(model.isWorking)
                        }.padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    } else if !ready {
                        VStack(spacing: 14) {
                            ProgressView().controlSize(.large)
                            Text(model.session.state == .starting ? "Đang khởi động Android…" : "Đang kết nối màn hình…")
                                .font(.callout).foregroundStyle(.secondary)
                        }
                    }
                    }
                }
                .overlay(alignment: .topLeading) {
                    if model.isDisplayDetached, model.isWorking, let status = model.workStatus ?? (model.frida.state == .installing ? model.frida.status : nil) {
                        HStack { ProgressView().controlSize(.small); Text(status).font(.caption) }
                            .padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                            .padding(12).allowsHitTesting(false)
                    }
                }
                .environment(\.colorScheme, .dark)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                Divider()
                VStack(spacing: 8) {
                    ScrollView(.vertical) {
                    VStack(spacing: 8) {
                    tool("Quay lại — trở về màn hình trước", icon: "chevron.left", enabled: running && (ready || !model.isWorking)) { model.key(4) }
                    tool("Home — về màn hình chính Android", icon: "house", enabled: running && (ready || !model.isWorking)) { model.key(3) }
                    tool("Đa nhiệm — xem các ứng dụng đang mở", icon: "square.on.square", enabled: running && (ready || !model.isWorking)) { model.key(187) }
                    Divider().padding(.horizontal, 8)
                    tool("Xoay màn hình — ứng dụng cần hỗ trợ đổi hướng", icon: "rotate.right", enabled: running && !model.isWorking) { model.rotateScreen() }
                    tool("Tăng âm lượng", icon: "speaker.plus", enabled: running && (ready || !model.isWorking)) { model.key(24) }
                    tool("Giảm âm lượng", icon: "speaker.minus", enabled: running && (ready || !model.isWorking)) { model.key(25) }
                    tool("Dán văn bản từ clipboard của Mac", icon: "doc.on.clipboard", enabled: ready, unavailable: native ? "Dùng ⌘V trong cửa sổ Android Emulator" : nil) { model.pasteToAndroid() }
                    Divider().padding(.horizontal, 8)
                    tool("Cài APK — chọn tập tin ứng dụng Android", icon: "shippingbox", enabled: running && !model.isWorking) { model.chooseAPK() }
                    tool("Chụp màn hình — lưu ảnh PNG trên Mac", icon: "camera", enabled: running && !model.isWorking) { model.saveScreenshot() }
                    if model.session.magiskAvailable {
                        tool("Xác minh root Magisk", icon: "lock.open", enabled: !model.isWorking) { model.verifyMagiskRoot() }
                    }
                    tool("Frida — mở bảng cài và quản lý frida-server", icon: "ant", enabled: running) { model.openInspector() }
                    }
                    }.scrollIndicators(.hidden)
                    tool("Công cụ Android", icon: "slider.horizontal.3", enabled: true) { model.openInspector() }
                }.padding(10).frame(width: 62)
            }
            Divider()
            HStack {
                Text(model.hoveredTool ?? model.notice ?? displayHint)
                    .lineLimit(2)
                Spacer()
                if model.frida.state == .running { Text("Frida \(model.frida.version ?? "")").foregroundStyle(.green) }
                if ready { Text("\(model.display.dimensions.width) × \(model.display.dimensions.height)").monospacedDigit() }
            }.font(.caption2).foregroundStyle(.secondary).padding(.horizontal, 18).padding(.vertical, 9)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }
    private func tool(_ title: String, icon: String, enabled: Bool, unavailable: String? = nil, action: @escaping () -> Void) -> some View {
        let hint = enabled ? title : "\(title) · \(unavailable ?? (model.isWorking ? "Đang xử lý thao tác khác" : "Chờ Android sẵn sàng"))"
        return VStack(spacing: 0) {
            Button(action: action) {
                Image(systemName: icon).font(.system(size: 17)).frame(width: 38, height: 34).contentShape(Rectangle())
            }.buttonStyle(.borderless).help(hint).accessibilityLabel(title).accessibilityHint(hint).disabled(!enabled)
        }.contentShape(Rectangle()).onHover { inside in
            model.hoveredTool = inside ? hint : nil
        }.help(hint)
    }
}
