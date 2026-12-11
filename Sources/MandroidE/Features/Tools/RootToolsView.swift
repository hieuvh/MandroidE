import MandroidCore
import SwiftUI

struct RootToolsView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            SectionHeading(title: "Root and System")
            StatusBadge(title: rootStatus, symbol: model.session.rootActive == true ? "checkmark.shield" : "shield",
                        tone: model.session.rootActive == true ? .success : .neutral)
            VStack(alignment: .leading, spacing: 6) {
                Toggle("Disable FLAG_SECURE in This Device", isOn: Binding(get: { profile.disableSecureFlag }, set: { value in
                    var changed = profile; changed.disableSecureFlag = value; model.update(changed)
                })).disabled(model.configurationLocked)
                Text("Enabled by default. Requires root (UID 0) and applies on boot. Protected content, including authentication screens, may appear in screenshots and video.")
                    .font(.caption).foregroundStyle(.secondary)
                if model.selectedIsRunning {
                    Text(model.capturePolicy.status).font(.caption).foregroundStyle(model.capturePolicy.isActive ? .green : .secondary)
                }
            }
            Divider()
            if profile.imageFlavor == .googlePlay {
                magiskControls(profile)
            } else {
            HStack {
                VStack(alignment: .leading, spacing: 5) {
                    Label("ADB Root", systemImage: "terminal").font(.callout.weight(.medium))
                    Text(profile.imageFlavor.supportsRoot
                         ? "Administrator access inside Android. Can be changed while the device is running."
                         : "Google Play uses Magisk su. Direct adb root is available on AOSP.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                if model.session.rootBusy { ProgressView().controlSize(.small) }
                if model.selectedIsRunning && profile.imageFlavor.supportsRoot {
                    Text(model.session.rootActive.map { $0 ? "UID 0" : "UID 2000" } ?? "Unverified")
                        .font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary)
                }
                Toggle("ADB Root", isOn: Binding(
                    get: { model.selectedIsRunning ? model.session.rootActive == true : profile.rootEnabled },
                    set: { model.toggleRoot($0) }
                )).labelsHidden().toggleStyle(.switch).disabled(model.isWorking || !profile.imageFlavor.supportsRoot)
            }
            }
            VStack(alignment: .leading, spacing: 5) {
                Toggle("Enable Writable /system", isOn: Binding(
                    get: { profile.writableSystem }, set: { value in
                        model.setWritableSystem(value, for: profile)
                    }
                )).font(.caption).disabled(model.configurationLocked)
                Text("Supports Android 12–15 on Google Play with Magisk and on AOSP. Root writes go to a private layer of up to 512 MB stored with the device's data. Disable this option and reboot to use the original system.")
                    .font(.caption).foregroundStyle(.secondary)
                if model.selectedIsRunning && model.session.systemWritable {
                    Label("/system Write Access Verified", systemImage: "checkmark.circle.fill")
                        .font(.caption).foregroundStyle(.green)
                }
            }
        }.sectionSurface()
    }
    private var rootStatus: String {
        if model.selectedIsRunning {
            if let root = model.session.rootActive { return root ? "Root Verified · UID 0" : "Standard Shell · UID 2000" }
            return "Shell Access Unverified"
        }
        if profile.magiskEnabled { return "Magisk Configured · Device Stopped" }
        if profile.rootEnabled || profile.automaticRoot { return "Automatic Root Selected · Device Stopped" }
        return "Root Disabled"
    }
    private func magiskControls(_ profile: DeviceProfile) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Google Play + Magisk", systemImage: "lock.open").font(.callout.weight(.medium))
                Spacer()
                if model.session.rootBusy { ProgressView().controlSize(.small) }
                if model.selectedIsRunning && profile.magiskEnabled {
                    Text(model.session.rootActive == true ? "su · UID 0" : "su · unverified")
                        .font(.system(.caption, design: .monospaced)).foregroundStyle(model.session.rootActive == true ? AppTheme.accent : .secondary)
                }
            }
            Text("Keep the Play Store and Play Services while running root commands through ADB su. Direct adb root remains locked on Google Play images.")
                .font(.caption).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 12) {
                Toggle("Boot with Magisk", isOn: Binding(
                    get: { profile.magiskEnabled }, set: { model.toggleMagisk($0) }
                )).toggleStyle(.switch).disabled(model.configurationLocked || (!model.selectedHasMagisk && !profile.magiskEnabled))
                Button(model.selectedHasMagisk ? "Reinstall Magisk" : "Install Magisk \(MagiskRelease.compatible(with: profile.androidVersion).version)") { model.installMagisk() }
                    .disabled(!model.selectedIsRunning || model.isWorking || profile.magiskEnabled)
            }
            Text(model.selectedHasMagisk
                 ? "Stop the device to change this mode. Disabling Magisk restores the original Google Play ramdisk."
                 : "Start the device with Magisk disabled, then install it. Downloads 13 MB from the official Magisk source. The device will reboot.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

}
