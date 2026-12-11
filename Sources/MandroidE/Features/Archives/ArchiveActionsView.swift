import MandroidCore
import SwiftUI

struct ArchiveActionsView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label("Sao lưu và nhân bản", systemImage: "externaldrive.badge.timemachine").font(.headline)
            Text("Giữ ứng dụng, tài khoản, dữ liệu Android và bản vá Magisk. Chỉ thực hiện khi máy đã tắt; runtime được dùng chung.")
                .font(.caption).foregroundStyle(.secondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 130), alignment: .leading)], alignment: .leading, spacing: 12) {
                Button("Sao lưu máy…", systemImage: "externaldrive.badge.plus") { model.chooseBackup(profile) }
                    .disabled(!model.canArchive(profile))
                Button("Nhân bản máy…", systemImage: "doc.on.doc") { model.deviceToClone = profile }
                    .disabled(!model.canArchive(profile))
                Button("Khôi phục…", systemImage: "arrow.counterclockwise") { model.chooseRestore() }
                    .disabled(!model.canManageArchives)
            }
            if let progress = model.archiveProgress {
                if let fraction = progress.fraction { ProgressView(value: fraction) }
                HStack(spacing: 10) {
                    if progress.fraction == nil { ProgressView().controlSize(.small) }
                    Text(progress.message).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                    Spacer()
                    Button("Hủy") { model.cancel() }.controlSize(.small)
                }
            } else if !model.canArchive(profile), !model.isWorking {
                Text(model.session.state != .stopped
                     ? "Tắt máy trước khi sao lưu hoặc nhân bản."
                     : "Máy chưa có dữ liệu để sao lưu. Khởi động rồi tắt máy trước.").font(.caption).foregroundStyle(.secondary)
            }
        }.sectionSurface()
    }

}
