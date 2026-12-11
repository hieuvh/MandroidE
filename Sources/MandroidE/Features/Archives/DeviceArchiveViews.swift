import MandroidCore
import SwiftUI
import UniformTypeIdentifiers

extension UTType {
    static let mandroideBackup = UTType(exportedAs: "app.mandroide.backup", conformingTo: .package)
}

struct PendingDeviceRestore: Identifiable {
    let id = UUID()
    let url: URL
    let manifest: DeviceBackupManifest
}

struct CloneDeviceView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    @State private var name: String
    init(model: AppModel, profile: DeviceProfile) {
        self.model = model; self.profile = profile
        _name = State(initialValue: String((profile.name + " (copy)").prefix(80)))
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Clone Device").font(.title2.bold())
            Text("Copy apps, accounts, Android data, and Magisk patches from \(profile.name). The new device has its own data, independent of the original.")
                .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("New device name").font(.callout.weight(.medium))
            TextField("New device name", text: $name).textFieldStyle(.roundedBorder).accessibilityLabel("New device name")
            HStack {
                Spacer()
                Button("Cancel") { model.deviceToClone = nil }.keyboardShortcut(.cancelAction)
                Button("Clone") { model.cloneDevice(profile, name: name) }
                    .keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(!validName || !model.canManageArchives)
            }
        }.padding(28).frame(width: 540)
    }
    private var validName: Bool { !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && name.count <= 80 && !name.contains(where: \.isNewline) }
}

struct RestoreDeviceView: View {
    @Bindable var model: AppModel
    let pending: PendingDeviceRestore
    @State private var name: String
    @State private var replaceSelected = false
    @State private var confirmReplacement = false
    init(model: AppModel, pending: PendingDeviceRestore) {
        self.model = model; self.pending = pending
        _name = State(initialValue: String((pending.manifest.profile.name + " (restored)").prefix(80)))
    }
    private var compatibleTarget: DeviceProfile? {
        guard let selected = model.selected, selected.androidVersion == pending.manifest.profile.androidVersion,
              selected.imageFlavor == pending.manifest.profile.imageFlavor else { return nil }
        return selected
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Restore Device").font(.title2.bold())
            VStack(alignment: .leading, spacing: 8) {
                Text(pending.manifest.profile.name).font(.headline)
                Text("\(pending.manifest.profile.androidVersion.title) · \(pending.manifest.profile.imageFlavor.title) · \(pending.manifest.architecture)")
                Text("Backup: \(pending.manifest.createdAt.formatted(date: .abbreviated, time: .shortened))")
                Text("Logical size: \(ByteCountFormatter.string(fromByteCount: pending.manifest.totalBytes, countStyle: .file))")
            }.font(.callout)
            Text("Create a new device from this backup. The matching architecture and system image revision \(pending.manifest.systemImage.revision) must be installed on this Mac. Runtimes are shared.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Toggle("Replace selected device data: \(compatibleTarget?.name ?? "no compatible device")", isOn: $replaceSelected)
                .disabled(compatibleTarget == nil)
                .onChange(of: replaceSelected) { _, replace in
                    name = String((replace ? compatibleTarget?.name ?? pending.manifest.profile.name : pending.manifest.profile.name + " (restored)").prefix(80))
                }
            Text("Restored device name").font(.callout.weight(.medium))
            TextField("Restored device name", text: $name).textFieldStyle(.roundedBorder).accessibilityLabel("Restored device name")
            HStack {
                Spacer()
                Button("Cancel") { model.pendingRestore = nil }.keyboardShortcut(.cancelAction)
                Button(replaceSelected ? "Replace Data…" : "Restore as New Device") {
                    if replaceSelected { confirmReplacement = true } else { restore() }
                }.keyboardShortcut(.defaultAction).buttonStyle(.borderedProminent)
                    .disabled(!model.canManageArchives || name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || name.count > 80 || name.contains(where: \.isNewline))
            }
        }.padding(28).frame(width: 610)
            .confirmationDialog("Replace data for \(compatibleTarget?.name ?? "selected device")?", isPresented: $confirmReplacement, titleVisibility: .visible) {
                Button("Replace All Device Data", role: .destructive) { restore() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("This device's apps, accounts, Android data, configuration, and Magisk patches will be replaced with the backup. The backup, runtimes, and other devices will be kept.")
            }
    }
    private func restore() {
        guard !replaceSelected || compatibleTarget != nil else { return }
        model.restoreDevice(pending, name: name, replacingID: replaceSelected ? compatibleTarget?.id : nil)
    }
}
