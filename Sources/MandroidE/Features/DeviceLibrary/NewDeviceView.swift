import MandroidCore
import SwiftUI

struct NewDeviceView: View {
    @Bindable var model: AppModel
    @State private var draft = DeviceCreationDraft()
    @State private var customHardware = false
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            SheetHeader(title: "New Device", subtitle: "Choose a configuration. Each device has its own app data.")
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Device name").font(.callout.weight(.medium))
                        TextField("Device name", text: $draft.name).textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Device name")
                            .onSubmit(create)
                    }
                    HStack(spacing: 16) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Android").font(.callout.weight(.medium))
                            Picker("Android version", selection: $draft.version) {
                                ForEach(AndroidVersion.allCases.reversed()) { Text("\($0.title) · API \($0.rawValue)").tag($0) }
                            }.labelsHidden()
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("System image").font(.callout.weight(.medium))
                            Picker("Android system image", selection: $draft.flavor) {
                                Text("Google Play").tag(SystemImageFlavor.googlePlay)
                                Text("AOSP").tag(SystemImageFlavor.aosp)
                            }.labelsHidden()
                        }
                    }
                    Text(draft.flavor == .googlePlay ? "Includes the Play Store and Play Services. Supports root through Magisk." : "Supports ADB root and writable /system. Google services are not included.")
                        .font(.caption).foregroundStyle(.secondary)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Device preset").font(.callout.weight(.medium))
                        Picker("Device preset", selection: Binding(get: { draft.preset }, set: { preset in
                            draft.selectPreset(preset)
                            if preset == .custom { customHardware = true }
                        })) {
                            ForEach(DevicePreset.allCases) { Text($0.title).tag($0) }
                        }.labelsHidden()
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { hardwareSummary }
                        VStack(alignment: .leading, spacing: 8) { hardwareSummary }
                    }
                    DisclosureGroup("Customize Hardware", isExpanded: $customHardware) {
                        DeviceConfigurationFields(hardware: $draft.hardware, memoryMB: $draft.memoryMB, cpuCount: $draft.cpuCount, showsPreset: false)
                            .padding(.top, 12)
                    }
                    Divider()
                    Toggle("Set Up Root Automatically", isOn: $draft.automaticRoot)
                    Text(draft.automaticRoot
                         ? (draft.flavor == .googlePlay ? "Install Magisk \(MagiskRelease.compatible(with: draft.version).version), reboot, and verify root. Grant Shell root access in Android on first use." : "Enable and verify ADB root (UID 0) on boot.")
                         : "Create a device with the original Android image and root disabled.")
                        .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    DisclosureGroup("Capture Protected Content") {
                        VStack(alignment: .leading, spacing: 8) {
                            Toggle("Disable FLAG_SECURE in This Device", isOn: $draft.disableSecureFlag)
                            Text("Requires root (UID 0). Protected content, including authentication screens, may appear in screenshots and video.").font(.caption).foregroundStyle(.secondary)
                        }.padding(.top, 10)
                    }
                    Toggle("Install Missing Runtime and Start Now", isOn: $draft.launchImmediately).disabled(model.session.state != .stopped)
                    if model.session.state != .stopped { InlineNotice(message: "Stop the running device, then start the new device to complete setup.") }
                    if let validation = draft.validationMessage { InlineNotice(message: validation, symbol: "exclamationmark.triangle") }
                }.padding(.trailing, 4)
            }
            HStack {
                Spacer()
                Button("Cancel") { model.showNewDevice = false }.keyboardShortcut(.cancelAction)
                Button("Create Device", action: create).buttonStyle(PrimaryActionStyle()).keyboardShortcut(.defaultAction)
                    .disabled(draft.validationMessage != nil || model.isWorking)
            }
        }.padding(28).frame(width: 600, height: 720).tint(AppTheme.accent)
            .onAppear { if model.session.state != .stopped { draft.launchImmediately = false } }
    }
    private var hardwareSummary: some View {
        Group {
            StatusBadge(title: "\(ByteCountFormatter.string(fromByteCount: Int64(draft.memoryMB) * 1_048_576, countStyle: .memory)) RAM", symbol: "memorychip")
            StatusBadge(title: "\(draft.cpuCount) CPU", symbol: "cpu")
            StatusBadge(title: "\(draft.hardware.width) × \(draft.hardware.height)", symbol: "display")
            StatusBadge(title: "\(draft.hardware.dataDiskGB) GB", symbol: "internaldrive")
        }
    }
    private func create() {
        guard draft.validationMessage == nil, !model.isWorking else { return }
        model.addDevice(name: draft.name, flavor: draft.flavor, version: draft.version,
                        automaticRoot: draft.automaticRoot, launchImmediately: draft.launchImmediately,
                        hardware: draft.hardware, memoryMB: draft.memoryMB, cpuCount: draft.cpuCount,
                        disableSecureFlag: draft.disableSecureFlag)
    }
}
