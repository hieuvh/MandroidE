import MandroidCore
import SwiftUI

struct RuntimeSetupView: View {
    @Bindable var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeading(title: "Thiết lập Android", subtitle: "Tải một lần từ Google. Không cần Android Studio, Java hay Homebrew.")
            Label("Cần tối thiểu \(model.selected?.imageFlavor.minimumFreeGB ?? 12) GB trống", systemImage: "internaldrive")
                .font(.callout).foregroundStyle(.secondary)
            if model.installProgress == nil {
                Button { model.prepareRuntime() } label: {
                    Label(model.isWorking ? "Đang kiểm tra…" : "Thiết lập Android", systemImage: "arrow.down.circle")
                }.buttonStyle(PrimaryActionStyle()).disabled(model.isWorking || model.session.state != .stopped)
            }
            if model.session.state != .stopped { Text("Tắt máy ảo trước khi cài thêm runtime.").font(.caption).foregroundStyle(.secondary) }
        }.sectionSurface()
    }
}
