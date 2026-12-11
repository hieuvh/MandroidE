import MandroidCore
import SwiftUI

struct ArchiveActionsView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Backup and Clone", systemImage: "externaldrive.badge.timemachine").font(.headline)
            Text("Preserve apps, accounts, Android data, and Magisk patches. The device must be stopped. Runtimes are shared.")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: 12) {
                Button("Back Up Device…", systemImage: "externaldrive.badge.plus") { model.chooseBackup(profile) }
                    .disabled(!model.canArchive(profile))
                Button("Clone Device…", systemImage: "doc.on.doc") { model.deviceToClone = profile }
                    .disabled(!model.canArchive(profile))
                Button("Restore…", systemImage: "arrow.counterclockwise") { model.chooseRestore() }
                    .disabled(!model.canManageArchives)
            }
            if let progress = model.archiveProgress {
                if let fraction = progress.fraction { ProgressView(value: fraction) }
                HStack(spacing: 10) {
                    if progress.fraction == nil { ProgressView().controlSize(.small) }
                    Text(progress.message).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    Spacer()
                    Button("Cancel") { model.cancel() }.controlSize(.small)
                }
            } else if !model.canArchive(profile), !model.isWorking {
                Text(model.session.state != .stopped
                     ? "Stop the device before backing up or cloning."
                     : "This device has no data to back up. Start it once, then stop it first.").font(.caption).foregroundStyle(.secondary)
            }
        }.sectionSurface()
    }

}
