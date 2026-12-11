import MandroidCore
import SwiftUI

struct GameControlsSettingsView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    private func change(_ edit: (inout GameControls) -> Void) {
        guard var updated = model.selected, updated.id == profile.id else { return }
        edit(&updated.gameControls); _ = model.update(updated)
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Điều khiển game và đa điểm", systemImage: "gamecontroller").font(.headline)
            Toggle("Ánh xạ WASD và phím hành động", isOn: Binding(get: { profile.gameControls.enabled }, set: { value in change { $0.enabled = value } }))
            Toggle("Trackpad đa điểm — bắt đầu bằng hai ngón", isOn: Binding(get: { profile.gameControls.trackpadEnabled }, set: { value in change { $0.trackpadEnabled = value } }))
            Toggle("Hiện vị trí phím trên màn hình", isOn: Binding(get: { profile.gameControls.showOverlay }, set: { value in change { $0.showOverlay = value } }))
            DisclosureGroup("Vị trí phím và cần điều khiển") {
            VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                axis("WASD X", value: Binding(get: { profile.gameControls.joystick.x }, set: { value in change { $0.joystick.x = value } }))
                axis("Y", value: Binding(get: { profile.gameControls.joystick.y }, set: { value in change { $0.joystick.y = value } }))
                Stepper("Bán kính: \(profile.gameControls.radius, format: .percent.precision(.fractionLength(0)))",
                        value: Binding(get: { profile.gameControls.radius }, set: { value in change { $0.radius = value } }), in: 0.02...0.25, step: 0.01)
            }
            ForEach(profile.gameControls.actions) { action in
                HStack {
                    Toggle(action.key.title, isOn: Binding(get: { action.enabled }, set: { value in change { controls in
                        if let index = controls.actions.firstIndex(where: { $0.key == action.key }) { controls.actions[index].enabled = value }
                    } })).frame(width: 95, alignment: .leading)
                    axis("X", value: actionAxis(action, x: true))
                    axis("Y", value: actionAxis(action, x: false))
                }
            }
            }.padding(.top, 10)
            }
            Divider()
            Label("Chuột FPS · F9 để khóa/mở", systemImage: "viewfinder").font(.subheadline.weight(.semibold))
            HStack {
                Text("Độ nhạy: \(profile.gameControls.fps.sensitivity, format: .number.precision(.fractionLength(1)))×").monospacedDigit()
                Slider(value: Binding(get: { profile.gameControls.fps.sensitivity }, set: { value in change { $0.fps.sensitivity = value } }), in: 0.1...5, step: 0.1)
                    .accessibilityLabel("Độ nhạy camera FPS")
            }
            Toggle("Đảo chiều camera dọc", isOn: Binding(get: { profile.gameControls.fps.invertY }, set: { value in change { $0.fps.invertY = value } }))
            DisclosureGroup("Vùng camera, bắn và ngắm") {
            VStack(alignment: .leading, spacing: 12) {
            fpsPoint("Camera", path: \.camera)
            Stepper("Vùng camera: \(profile.gameControls.fps.radius, format: .percent.precision(.fractionLength(0))) cạnh ngắn",
                    value: Binding(get: { profile.gameControls.fps.radius }, set: { value in change { $0.fps.radius = value } }), in: 0.05...0.4, step: 0.01)
            fpsPoint("Trái · Bắn", path: \.fire)
            Toggle("Chuột phải cho nút ngắm", isOn: Binding(get: { profile.gameControls.fps.aimEnabled }, set: { value in change { $0.fps.aimEnabled = value } }))
            fpsPoint("Phải · Ngắm", path: \.aim)
            }.padding(.top, 10)
            }
            Text("Bật ánh xạ game, chọn màn hình Android rồi nhấn F9 / Fn-F9 hoặc nút tâm ngắm để khóa chuột. Di chuột xoay camera; chuột trái cho nút bắn, chuột phải cho nút ngắm. Cách giữ hoặc bật/tắt ngắm tùy cài đặt của game. Escape mở khóa và nhả các nút, không gửi Quay lại vào game. Mất focus hoặc kết nối sẽ tự mở khóa. Kéo các mốc CAM, BẮN, NGẮM trong Sắp xếp để khớp bố cục game.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if model.display.state == .streaming {
                Button("Kéo để sắp xếp phím trên màn hình", systemImage: "hand.draw") { model.editGameControls(true) }
                    .disabled(!profile.gameControls.enabled || model.isWorking)
            }
            Text("Nhấp màn hình Android để nhận phím. F8 / Fn-F8 hoặc ⌘⇧G bật/tắt chế độ game trước khi gõ văn bản. Option-kéo chuột mô phỏng hai ngón đối xứng quanh tâm màn hình. Trackpad dùng vị trí ngón tuyệt đối; cử chỉ macOS có thể chiếm sự kiện.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.disabled(profile.displayMode == .nativeWindow || model.isWorking)
        if profile.displayMode == .nativeWindow {
            Text("Chọn hiển thị Trong MandroidE để dùng ánh xạ phím và đa điểm của MandroidE, kể cả khi tách màn hình.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }
    private func axis(_ title: String, value: Binding<Double>) -> some View {
        Stepper("\(title): \(value.wrappedValue, format: .percent.precision(.fractionLength(0)))", value: value, in: 0...1, step: 0.01)
    }
    private func actionAxis(_ action: GameActionBinding, x: Bool) -> Binding<Double> {
        Binding(get: { x ? action.position.x : action.position.y }, set: { value in change { controls in
            guard let index = controls.actions.firstIndex(where: { $0.key == action.key }) else { return }
            if x { controls.actions[index].position.x = value } else { controls.actions[index].position.y = value }
        } })
    }
    private func fpsPoint(_ title: String, path: WritableKeyPath<FPSControls, NormalizedTouchPoint>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.callout.weight(.medium))
            HStack {
                axis("X", value: fpsAxis(path, x: true))
                axis("Y", value: fpsAxis(path, x: false))
            }
        }
    }
    private func fpsAxis(_ path: WritableKeyPath<FPSControls, NormalizedTouchPoint>, x: Bool) -> Binding<Double> {
        Binding(get: { x ? profile.gameControls.fps[keyPath: path].x : profile.gameControls.fps[keyPath: path].y }, set: { value in change { controls in
            if x { controls.fps[keyPath: path].x = value } else { controls.fps[keyPath: path].y = value }
        } })
    }
}

struct GameControlsOverlay: View {
    @Bindable var model: AppModel
    @State private var dragID: String?
    @State private var dragLocation: CGPoint?
    var body: some View {
        GeometryReader { geometry in
            if let controls = model.selected?.gameControls, controls.enabled, controls.showOverlay || model.isEditingGameControls {
                let rect = ScreenCoordinates.contentRect(in: CGRect(origin: .zero, size: geometry.size), dimensions: model.display.dimensions)
                let radius = controls.radius * min(rect.width, rect.height)
                ZStack(alignment: .topLeading) {
                    if model.isEditingGameControls {
                        Color.black.opacity(0.15).contentShape(Rectangle()).onTapGesture {}
                    }
                    Circle().stroke(.white.opacity(0.6), style: StrokeStyle(lineWidth: 2, dash: [5, 4]))
                        .frame(width: radius * 2, height: radius * 2)
                        .position(position("wasd", controls.joystick, in: rect))
                    marker("wasd", label: "WASD", point: controls.joystick, rect: rect)
                    ForEach(controls.actions.filter(\.enabled)) { action in
                        marker(action.id, label: action.key.title, point: action.position, rect: rect)
                    }
                    if model.isEditingGameControls || model.isPointerCaptured {
                        let cameraRadius = controls.fps.radius * min(rect.width, rect.height)
                        Rectangle().stroke(.orange.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
                            .frame(width: cameraRadius * 2, height: cameraRadius * 2)
                            .position(position("camera", controls.fps.camera, in: rect)).allowsHitTesting(false)
                        marker("camera", label: "CAM", point: controls.fps.camera, rect: rect)
                        marker("fire", label: "BẮN", point: controls.fps.fire, rect: rect)
                        if controls.fps.aimEnabled { marker("aim", label: "NGẮM", point: controls.fps.aim, rect: rect) }
                    }
                    if model.isEditingGameControls {
                        Text("Kéo WASD và các nút đến vị trí điều khiển trong game, rồi chọn Xong.")
                            .font(.caption).padding(12).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                            .padding(12).allowsHitTesting(false)
                    }
                }.coordinateSpace(name: "game-control-layout")
            }
        }.allowsHitTesting(model.isEditingGameControls)
    }
    private func position(_ id: String, _ point: NormalizedTouchPoint, in rect: CGRect) -> CGPoint {
        if dragID == id, let dragLocation { return CGPoint(x: min(max(dragLocation.x, rect.minX), rect.maxX), y: min(max(dragLocation.y, rect.minY), rect.maxY)) }
        return CGPoint(x: rect.minX + point.x * rect.width, y: rect.minY + point.y * rect.height)
    }
    private func marker(_ id: String, label: String, point: NormalizedTouchPoint, rect: CGRect) -> some View {
        Text(label).font(.system(.caption, design: .monospaced).weight(.bold))
            .foregroundStyle(.white).padding(10)
            .background(.blue.opacity(model.isEditingGameControls ? 0.85 : 0.5), in: Capsule())
            .overlay(Capsule().stroke(.white.opacity(0.8)))
            .position(position(id, point, in: rect))
            .gesture(DragGesture(minimumDistance: 1, coordinateSpace: .named("game-control-layout"))
                .onChanged { value in dragID = id; dragLocation = value.location }
                .onEnded { value in
                    guard rect.width > 0, rect.height > 0 else { return }
                    model.moveGameControl(id, to: .init(x: min(1, max(0, (value.location.x - rect.minX) / rect.width)),
                                                       y: min(1, max(0, (value.location.y - rect.minY) / rect.height))))
                    dragID = nil; dragLocation = nil
                })
    }
}
