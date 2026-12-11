import AppKit
import MandroidCore
import SwiftUI

@main
struct MandroidEApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var model: AppModel

    init() {
        let args = CommandLine.arguments
        let root: URL?
        if let index = args.firstIndex(of: "--data-root"), args.indices.contains(index + 1), args[index + 1].hasPrefix("/") {
            root = URL(fileURLWithPath: args[index + 1], isDirectory: true)
        } else { root = nil }
        _model = State(initialValue: AppModel(paths: RuntimePaths(root: root)))
    }

    var body: some Scene {
        WindowGroup("MandroidE") {
            MainView(model: model)
                .onAppear { delegate.model = model }
                .frame(minWidth: 920, minHeight: 650)
        }
        .defaultSize(width: 1080, height: 760)
        .windowToolbarStyle(.unified(showsTitle: false))
        .commands {
            SidebarCommands()
            InspectorCommands()
            CommandMenu("Thiết bị") {
                Button("Tổng quan") { model.navigate(to: .overview) }.keyboardShortcut("1")
                Button("Cấu hình") { model.navigate(to: .configuration) }.keyboardShortcut("2")
                Button("Điều khiển") { model.navigate(to: .controls) }.keyboardShortcut("3")
                Button("Công cụ") { model.navigate(to: .tools) }.keyboardShortcut("4")
            }
            CommandGroup(replacing: .newItem) {
                Button("Máy ảo mới…") { model.showNewDevice = true }
                    .keyboardShortcut("n").disabled(model.isWorking)
            }
            CommandMenu("Android") {
                Button(model.isPointerCaptured ? "Mở khóa chuột FPS" : "Khóa chuột FPS") { model.togglePointerCapture() }
                    .keyboardShortcut(KeyEquivalent(Character(UnicodeScalar(NSF9FunctionKey)!)), modifiers: [])
                    .disabled(!model.isPointerCaptured && !model.canCapturePointer)
                Button("Bật/tắt ánh xạ phím game") { model.toggleGameControls() }
                    .keyboardShortcut("g", modifiers: [.command, .shift])
                    .disabled(model.session.state != .running || model.activeDisplayMode == .nativeWindow || model.isWorking)
                Divider()
                Button(model.isDisplayDetached ? "Gắn lại màn hình" : "Tách màn hình Android") {
                    if model.isDisplayDetached { model.attachDisplay() } else { model.detachDisplay() }
                }.keyboardShortcut("d", modifiers: [.command, .shift])
                    .disabled(model.session.state == .stopped || model.activeDisplayMode == .nativeWindow)
                Divider()
                Button("Khởi động máy ảo") { model.start() }
                    .keyboardShortcut("r").disabled(!model.runtimeReady || model.isWorking || model.session.state != .stopped)
                Button("Tắt máy ảo") { model.stop() }
                    .disabled(model.session.state != .running || model.isWorking)
                Divider()
                Button("Sao lưu máy đã chọn…") { if let profile = model.selected { model.chooseBackup(profile) } }
                    .disabled(model.selected.map { !model.canArchive($0) } ?? true)
                Button("Nhân bản máy đã chọn…") { model.deviceToClone = model.selected }
                    .disabled(model.selected.map { !model.canArchive($0) } ?? true)
                Button("Khôi phục từ bản sao lưu…") { model.chooseRestore() }
                    .disabled(!model.canManageArchives)
                Divider()
                Button("Mở Google Play Store") { model.openPlayStore() }
                    .disabled(!model.selectedIsRunning || !model.session.googleServicesReady || model.isWorking)
                Button("Cài APK…") { model.chooseAPK() }
                    .keyboardShortcut("i").disabled(!model.selectedIsRunning || model.isWorking)
                Button("Mở ADB shell") { model.openShell() }
                    .keyboardShortcut("t").disabled(!model.selectedIsRunning || model.isWorking)
                Button("Xác minh root Magisk") { model.verifyMagiskRoot() }
                    .disabled(!model.selectedIsRunning || !model.session.magiskAvailable || model.isWorking)
                Button("Mở root shell Magisk") { model.openRootShell() }
                    .disabled(!model.selectedIsRunning || !model.session.magiskAvailable || model.session.rootActive != true || model.isWorking)
                Divider()
                Button("Mở thư mục dữ liệu") { model.revealData() }
            }
        }
    }
}

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    var model: AppModel?
    private var terminating = false
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSWindow.allowsAutomaticWindowTabbing = false
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, !terminating else { return .terminateNow }
        terminating = true
        Task {
            await model.shutdown()
            NSApp.reply(toApplicationShouldTerminate: true)
        }
        return .terminateLater
    }
}
