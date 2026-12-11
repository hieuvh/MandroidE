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
            Text("Runs as root in Android. The server version must match the Frida client on your Mac.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Frida version").font(.caption).foregroundStyle(.secondary)
                    TextField("Match Client or Use Latest", text: $model.fridaVersion)
                        .textFieldStyle(.roundedBorder).accessibilityLabel("Frida version")
                        .disabled(model.isWorking || model.frida.state == .running)
                }
                Button("Detect Mac Client") { model.detectFridaVersion() }.disabled(model.isWorking || model.frida.state == .running)
            }
            if model.selected?.androidVersion == .android12 {
                HStack {
                    Button("Use Frida 16.7.19 for Android 12") { model.fridaVersion = "16.7.19" }
                        .disabled(model.isWorking || model.frida.state == .running)
                    Button("Copy Java Template") { model.copyAndroid12JavaTemplate() }
                }
                Text("For client/server 16.7.19, place Java.deoptimizeEverything() and your hooks inside Java.scheduleOnMainThread(). With writable /system enabled, the write layer must be mounted before zygote. Deoptimization may slow down Android apps.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if model.selected?.androidVersion == .android12L {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Button("Use Frida 17.31.1") { model.fridaVersion = "17.31.1" }
                            .disabled(model.isWorking || model.frida.state == .running)
                        if model.selected?.imageFlavor == .googlePlay {
                            Button("Use Frida 16.7.19") { model.fridaVersion = "16.7.19" }
                                .disabled(model.isWorking || model.frida.state == .running)
                        }
                    }
                    Button("Copy API 32 Java Template") { model.copyAndroid12LJavaTemplate() }
                }
                Text(model.selected?.imageFlavor == .googlePlay
                     ? "ARM64: use client/server 17.31.1 and the API 32 Java template after disabling Zygisk and performing a cold boot. The Python API requires bundled frida-java-bridge 7.1.0. The template matches the selected version; Frida 16.7.19 still includes Java. Keep the shim and hooks in the same agent. Deoptimization may reduce performance."
                     : "ARM64: use the API 32 Java template with client/server 17.31.1. It validates the ART layout, adds deoptimization support, and runs hooks on the main thread. Keep the shim and hooks in the same agent. Deoptimization may reduce performance. The Python API requires bundled frida-java-bridge 7.1.0.")
                    .font(.caption).foregroundStyle(.secondary)
                if model.selected?.imageFlavor == .googlePlay, HostArchitecture.current == .arm64 {
                    Button("Disable Zygisk and Reboot") { model.prepareFridaAPI32() }
                        .disabled(!model.selectedIsRunning || !model.session.magiskAvailable || model.isWorking)
                    Text("Magisk's default Zygisk configuration can cause ART crashes on Google Play API 32 images. This disables Zygisk and reboots the selected device while keeping app data. Modules that require Zygisk will stop working until you enable it again in Magisk and reboot.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            HStack {
                if model.frida.state == .running {
                    Button("Stop Frida") { model.stopFrida() }.disabled(model.isWorking)
                } else {
                    Button("Install and Start frida-server") {
                        model.startFrida()
                    }.disabled(!model.selectedIsRunning || model.isWorking)
                }
                if model.frida.state == .installing { ProgressView().controlSize(.small) }
                Spacer()
                if model.frida.clientCommand != nil {
                    Button("Copy Connection Command") { model.copyFridaCommand() }
                }
            }
            if let command = model.frida.clientCommand {
                Text(command).font(.system(.caption, design: .monospaced)).textSelection(.enabled)
                Text("The server listens only on Android loopback. Mac connections use ADB forwarding. Frida stops when the device shuts down.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if let error = model.frida.lastError {
                Text(error).font(.caption).foregroundStyle(.orange).textSelection(.enabled)
            }
            if let notice = model.notice { Text(notice).font(.caption).foregroundStyle(.secondary) }
        }.sectionSurface()
    }
}
