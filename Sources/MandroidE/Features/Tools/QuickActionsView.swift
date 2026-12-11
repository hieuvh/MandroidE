import MandroidCore
import SwiftUI

struct QuickActionsView: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Quick Actions").font(.headline)
                Spacer()
                Text("Drop an APK here").font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125))], spacing: 10) {
                if model.selected?.imageFlavor == .googlePlay {
                    action("Play Store", icon: "bag", handler: model.openPlayStore)
                }
                action("Install APK", icon: "shippingbox", handler: model.chooseAPK)
                action("ADB Shell", icon: "terminal", handler: model.openShell)
                action("Screenshot", icon: "camera", handler: model.saveScreenshot)
            }
            if model.selected?.magiskEnabled == true {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 125))], spacing: 10) {
                    action("Open Magisk", icon: "lock.open", handler: model.openMagisk)
                    action("Verify Root", icon: "checkmark.shield", handler: model.verifyMagiskRoot)
                    Button { model.openRootShell() } label: {
                        Label("Root shell", systemImage: "terminal.fill").frame(maxWidth: .infinity).padding(.vertical, 10)
                    }.disabled(!model.selectedIsRunning || model.isWorking || model.session.rootActive != true)
                }
                Text("If Magisk asks for Shell access in Android, select Grant. The status should then show su · UID 0.")
                    .font(.caption).foregroundStyle(.secondary)
                Text("On first use, if Magisk shows “Requires Additional Setup”, select OK and wait for Android to reboot. Then select Reconnect and verify root.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 125))], spacing: 10) {
                Button { model.key(4) } label: { Label("Back", systemImage: "chevron.left") }
                Button { model.key(3) } label: { Label("Home", systemImage: "house") }
                Button { model.key(187) } label: { Label("Recent Apps", systemImage: "square.on.square") }
                Button("Verify /system") { model.remountSystem() }
                    .disabled(model.session.rootActive != true || model.selected?.writableSystem != true)
            }.disabled(!model.selectedIsRunning || model.isWorking)
            Text(model.selectedIsRunning ? model.session.serial ?? "" : "Start the device to use these tools.")
                .font(AppTheme.TypeStyle.mono).foregroundStyle(.secondary)
            if model.selected?.imageFlavor == .googlePlay {
                Label(model.selectedIsRunning && model.session.googleServicesReady
                      ? "Play Store, Play Services, and Google Services Framework verified."
                      : "Includes Google Play Store, Google Play Services, and Google Services Framework.",
                      systemImage: model.selectedIsRunning && model.session.googleServicesReady ? "checkmark.seal" : "bag")
                    .font(.caption).foregroundStyle(model.session.googleServicesReady ? AppTheme.accent : .secondary)
                Text("Sign in to your Google account in Android to download apps from the Play Store.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Text(model.selected?.imageFlavor == .aosp
                 ? "AOSP does not include the Play Store or Google Play Services. The Android display appears inside MandroidE."
                 : "Use the Android display, mouse, and keyboard directly inside MandroidE.")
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
