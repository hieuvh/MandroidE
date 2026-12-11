import SwiftUI

struct SessionLogView: View {
    @Bindable var model: AppModel
    var body: some View {
        DisclosureGroup(isExpanded: $model.showLog) {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView {
                    Text(model.session.log.isEmpty ? "Nhật ký phiên làm việc sẽ xuất hiện ở đây." : model.session.log)
                        .font(AppTheme.TypeStyle.mono).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 140)
                Button("Mở nhật ký chi tiết emulator") { model.revealEmulatorLog() }
                    .disabled(model.session.logURL == nil)
            }.padding(.top, 12)
        } label: { Label("Nhật ký phiên làm việc", systemImage: "text.alignleft").font(.callout) }
        .foregroundStyle(.secondary)
    }}
