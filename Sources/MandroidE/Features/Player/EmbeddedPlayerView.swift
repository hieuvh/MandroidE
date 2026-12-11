import MandroidCore
import SwiftUI

struct EmbeddedPlayerView: View {
    @Bindable var model: AppModel
    private let accent = AppTheme.accent
    private var ready: Bool { model.display.state == .streaming }
    private var running: Bool { model.selectedIsRunning }
    private var native: Bool { model.activeDisplayMode == .nativeWindow }
    private var displayHint: String {
        if model.isPointerCaptured { return "FPS Mouse Captured · Move to look · Left: fire · Right: aim · Esc / F9: release" }
        if running, model.selected?.disableSecureFlag == true, !model.capturePolicy.isActive {
            return model.capturePolicy.status
        }
        return native ? "Native rendering in Android Emulator" : "Click to tap · Drag to swipe · ⌘V to paste"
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
                    }.help("Toggle Game Key Mapping · F8 / ⌘⇧G").accessibilityLabel("Toggle Game Key Mapping").disabled(!ready || model.isWorking)
                    if model.selected?.gameControls.enabled == true {
                        Button { model.togglePointerCapture() } label: {
                            Image(systemName: model.isPointerCaptured ? "viewfinder.circle.fill" : "viewfinder.circle")
                        }.help("Capture or release FPS mouse · F9 / Fn-F9 · Escape to release")
                            .accessibilityLabel(model.isPointerCaptured ? "Release FPS Mouse" : "Capture FPS Mouse")
                            .disabled(!model.isPointerCaptured && !model.canCapturePointer)
                        Button(model.isEditingGameControls ? "Done" : "Arrange") { model.editGameControls(!model.isEditingGameControls) }
                            .disabled(!ready || model.isWorking)
                    }
                    Button {
                        if model.isDisplayDetached { model.attachDisplay() } else { model.detachDisplay() }
                    } label: {
                        Label(model.isDisplayDetached ? "Dock" : "Detach Display", systemImage: model.isDisplayDetached ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right")
                    }.labelStyle(.iconOnly).fixedSize().help(model.isDisplayDetached ? "Return the Android display to the main window" : "Open the Android display in a separate window without rebooting")
                }
                if model.session.rootActive == true {
                    if model.isDisplayDetached || model.showInspector {
                        Image(systemName: "lock.open").foregroundStyle(accent).help("Root Verified · UID 0")
                    } else {
                        Label(model.session.magiskAvailable ? "Magisk · UID 0" : "ADB · UID 0", systemImage: "lock.open")
                            .font(.caption).foregroundStyle(accent)
                    }
                }
                Button {
                    if model.session.state == .starting { model.cancel() } else { model.stop() }
                } label: {
                    Label(model.session.state == .starting ? "Cancel" : "Stop Device", systemImage: "power")
                }.labelStyle(.iconOnly).fixedSize().help("Stop the device and save Android data").disabled(model.isWorking && model.session.state != .starting)
            }.padding(.horizontal, 20).padding(.vertical, 14)
            Divider()
            HStack(spacing: 0) {
                ZStack {
                    Color.black
                    if native {
                        VStack(spacing: 16) {
                            Image(systemName: "macwindow.on.rectangle").font(.system(size: 42))
                            Text("Android Is in a Separate Window").font(.title3)
                            Text("Use the mouse and keyboard directly in Android Emulator.\nThis mode avoids encoding and streaming video back to MandroidE.")
                                .multilineTextAlignment(.center).foregroundStyle(.secondary)
                            Text("To change the display mode, stop the device and open Configuration.").font(.caption).foregroundStyle(.secondary)
                        }.padding(32)
                    } else {
                    AndroidScreenView(view: model.videoView)
                    if ready { GameControlsOverlay(model: model) }
                    if model.isPointerCaptured {
                        VStack(spacing: 0) {
                            Text("FPS MOUSE CAPTURED · Esc / F9 to release")
                                .font(.caption2.weight(.semibold)).padding(8).background(.ultraThinMaterial, in: Capsule()).padding(12)
                            Spacer()
                        }.allowsHitTesting(false)
                    }
                    if model.display.state == .failed || model.videoRenderError != nil {
                        VStack(spacing: 14) {
                            Image(systemName: "display.trianglebadge.exclamationmark").font(.largeTitle)
                            Text(model.videoRenderError ?? model.display.lastError ?? "Display disconnected.")
                                .font(.callout).multilineTextAlignment(.center).frame(maxWidth: 390)
                            Button("Reconnect") { model.reconnectDisplay() }.disabled(model.isWorking)
                        }.padding(28).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    } else if !ready {
                        VStack(spacing: 14) {
                            ProgressView().controlSize(.large)
                            Text(model.session.state == .starting ? "Starting Android…" : "Connecting display…")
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
                    tool("Back — return to the previous screen", icon: "chevron.left", enabled: running && (ready || !model.isWorking)) { model.key(4) }
                    tool("Home — return to the Android home screen", icon: "house", enabled: running && (ready || !model.isWorking)) { model.key(3) }
                    tool("Recent Apps — view open apps", icon: "square.on.square", enabled: running && (ready || !model.isWorking)) { model.key(187) }
                    Divider().padding(.horizontal, 8)
                    tool("Rotate Screen — the app must support rotation", icon: "rotate.right", enabled: running && !model.isWorking) { model.rotateScreen() }
                    tool("Volume Up", icon: "speaker.plus", enabled: running && (ready || !model.isWorking)) { model.key(24) }
                    tool("Volume Down", icon: "speaker.minus", enabled: running && (ready || !model.isWorking)) { model.key(25) }
                    tool("Paste Text from Mac Clipboard", icon: "doc.on.clipboard", enabled: ready, unavailable: native ? "Use ⌘V in the Android Emulator window" : nil) { model.pasteToAndroid() }
                    Divider().padding(.horizontal, 8)
                    tool("Install APK — select an Android app package", icon: "shippingbox", enabled: running && !model.isWorking) { model.chooseAPK() }
                    tool("Take Screenshot — save a PNG on your Mac", icon: "camera", enabled: running && !model.isWorking) { model.saveScreenshot() }
                    if model.session.magiskAvailable {
                        tool("Verify Magisk Root", icon: "lock.open", enabled: !model.isWorking) { model.verifyMagiskRoot() }
                    }
                    tool("Frida — install and manage frida-server", icon: "ant", enabled: running) { model.openInspector() }
                    }
                    }.scrollIndicators(.hidden)
                    tool("Android Tools", icon: "slider.horizontal.3", enabled: true) { model.openInspector() }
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
        let hint = enabled ? title : "\(title) · \(unavailable ?? (model.isWorking ? "Another operation is in progress" : "Waiting for Android to be ready"))"
        return VStack(spacing: 0) {
            Button(action: action) {
                Image(systemName: icon).font(.system(size: 17)).frame(width: 38, height: 34).contentShape(Rectangle())
            }.buttonStyle(.borderless).help(hint).accessibilityLabel(title).accessibilityHint(hint).disabled(!enabled)
        }.contentShape(Rectangle()).onHover { inside in
            model.hoveredTool = inside ? hint : nil
        }.help(hint)
    }
}
