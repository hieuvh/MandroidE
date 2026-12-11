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
            Label("Game Controls and Multitouch", systemImage: "gamecontroller").font(.headline)
            Toggle("Map WASD and Action Keys", isOn: Binding(get: { profile.gameControls.enabled }, set: { value in change { $0.enabled = value } }))
            Toggle("Trackpad Multitouch — Start with Two Fingers", isOn: Binding(get: { profile.gameControls.trackpadEnabled }, set: { value in change { $0.trackpadEnabled = value } }))
            Toggle("Show Key Positions on Screen", isOn: Binding(get: { profile.gameControls.showOverlay }, set: { value in change { $0.showOverlay = value } }))
            DisclosureGroup("Key and Joystick Positions") {
            VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                axis("WASD X", value: Binding(get: { profile.gameControls.joystick.x }, set: { value in change { $0.joystick.x = value } }))
                axis("Y", value: Binding(get: { profile.gameControls.joystick.y }, set: { value in change { $0.joystick.y = value } }))
                Stepper("Radius: \(profile.gameControls.radius, format: .percent.precision(.fractionLength(0)))",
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
            Label("FPS Mouse · F9 to Capture or Release", systemImage: "viewfinder").font(.subheadline.weight(.semibold))
            HStack {
                Text("Sensitivity: \(profile.gameControls.fps.sensitivity, format: .number.precision(.fractionLength(1)))×").monospacedDigit()
                Slider(value: Binding(get: { profile.gameControls.fps.sensitivity }, set: { value in change { $0.fps.sensitivity = value } }), in: 0.1...5, step: 0.1)
                    .accessibilityLabel("FPS camera sensitivity")
            }
            Toggle("Invert Vertical Camera", isOn: Binding(get: { profile.gameControls.fps.invertY }, set: { value in change { $0.fps.invertY = value } }))
            DisclosureGroup("Camera, Fire, and Aim Regions") {
            VStack(alignment: .leading, spacing: 12) {
            fpsPoint("Camera", path: \.camera)
            Stepper("Camera region: \(profile.gameControls.fps.radius, format: .percent.precision(.fractionLength(0))) of the shorter edge",
                    value: Binding(get: { profile.gameControls.fps.radius }, set: { value in change { $0.fps.radius = value } }), in: 0.05...0.4, step: 0.01)
            fpsPoint("Left · Fire", path: \.fire)
            Toggle("Map Right Mouse Button to Aim", isOn: Binding(get: { profile.gameControls.fps.aimEnabled }, set: { value in change { $0.fps.aimEnabled = value } }))
            fpsPoint("Right · Aim", path: \.aim)
            }.padding(.top, 10)
            }
            Text("Enable game mapping, select the Android display, and press F9 / Fn-F9 or the crosshair button to capture the mouse. Move the mouse to look around, left-click to fire, and right-click to aim. Hold or toggle behavior depends on the game's settings. Escape releases the mouse and all buttons without sending Back to the game. Losing focus or disconnecting also releases the mouse. Drag the CAM, FIRE, and AIM markers in Arrange mode to match your game's layout.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            if model.display.state == .streaming {
                Button("Arrange Controls on Screen", systemImage: "hand.draw") { model.editGameControls(true) }
                    .disabled(!profile.gameControls.enabled || model.isWorking)
            }
            Text("Click the Android display to send keyboard input. Use F8 / Fn-F8 or ⌘⇧G to toggle game mode before typing text. Option-drag simulates two fingers mirrored around the center. The trackpad uses absolute finger positions; macOS gestures may intercept events.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }.disabled(profile.displayMode == .nativeWindow || model.isWorking)
        if profile.displayMode == .nativeWindow {
            Text("Select the Embedded in MandroidE display mode to use key mapping and multitouch, including in a detached display.")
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
                        marker("fire", label: "FIRE", point: controls.fps.fire, rect: rect)
                        if controls.fps.aimEnabled { marker("aim", label: "AIM", point: controls.fps.aim, rect: rect) }
                    }
                    if model.isEditingGameControls {
                        Text("Drag WASD and the buttons to match your game's controls, then select Done.")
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
