import AppKit
import MandroidCore
import UniformTypeIdentifiers

extension AppModel {
    func toggleGameControls() {
        guard var profile = selected, activeDisplayMode == .embedded, !isWorking else { return }
        profile.gameControls.enabled.toggle()
        _ = update(profile)
    }

    func editGameControls(_ editing: Bool) {
        guard let profile = selected else { return }
        isEditingGameControls = editing && display.state == .streaming && activeDisplayMode == .embedded && profile.gameControls.enabled
        if isEditingGameControls { navigation.closeInspector() }
        videoView.configure(controls: profile.gameControls, editing: isEditingGameControls)
    }

    func togglePointerCapture() {
        if let event = NSApp.currentEvent, event.type == .keyDown, event.isARepeat { return }
        guard isPointerCaptured || canCapturePointer else { return }
        do { try videoView.togglePointerCapture() }
        catch { errorMessage = error.localizedDescription }
    }

    func moveGameControl(_ id: String, to point: NormalizedTouchPoint) {
        guard var profile = selected, point.isValid else { return }
        if id == "wasd" { profile.gameControls.joystick = point }
        else if id == "camera" { profile.gameControls.fps.camera = point }
        else if id == "fire" { profile.gameControls.fps.fire = point }
        else if id == "aim" { profile.gameControls.fps.aim = point }
        else if let index = profile.gameControls.actions.firstIndex(where: { $0.id == id }) { profile.gameControls.actions[index].position = point }
        _ = update(profile)
    }

    func startDisplay() async throws {
        guard let serial = session.serial, session.state == .running else { return }
        guard activeDisplayMode == .embedded else { return }
        videoRenderError = nil
        try await display.start(serial: serial, deviceID: session.profileID, quality: selected?.displayQuality ?? .balanced)
    }

    func reconnectDisplay() { perform(kind: .player) { try await self.startDisplay() } }

    func rotateScreen() { perform(kind: .player) { try await self.session.rotateScreen() } }

    func stopDisplayIfNeeded() async {
        if session.state == .stopped { try? await frida.stop(); await capturePolicy.stop(); await display.stop(); attachDisplay() }
    }

    func pasteToAndroid() {
        guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
            notice = "Clipboard trên Mac chưa có văn bản để dán."; return
        }
        if display.state == .streaming { display.paste(text) }
        else if activeDisplayMode == .nativeWindow {
            notice = "Dán trực tiếp trong cửa sổ Android Emulator bằng ⌘V."
        } else { notice = "Kết nối lại màn hình trước khi dán văn bản." }
    }

    func detachDisplay() {
        guard activeDisplayMode == .embedded, session.state != .stopped else { return }
        editGameControls(false)
        isDisplayDetached = true
        if displayWindow == nil { displayWindow = DetachedDisplayWindow(model: self) }
        displayWindow?.present()
    }

    func attachDisplay() {
        editGameControls(false)
        displayWindow?.close()
        isDisplayDetached = false; hoveredTool = nil
    }

    func openInspector() {
        videoView.releaseInput()
        navigate(to: .tools)
        if let main = NSApp.windows.first(where: { $0 !== displayWindow?.window && $0.canBecomeMain && $0.title == "MandroidE" }) {
            main.makeKeyAndOrderFront(nil)
        }
    }
}
