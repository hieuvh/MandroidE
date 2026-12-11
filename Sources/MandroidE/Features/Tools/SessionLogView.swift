import SwiftUI

struct SessionLogView: View {
    @Bindable var model: AppModel
    var body: some View {
        DisclosureGroup(isExpanded: $model.showLog) {
            VStack(alignment: .leading, spacing: 10) {
                ScrollView {
                    Text(model.session.log.isEmpty ? "Session logs will appear here." : model.session.log)
                        .font(AppTheme.TypeStyle.mono).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }.frame(height: 140)
                Button("Open Detailed Emulator Log") { model.revealEmulatorLog() }
                    .disabled(model.session.logURL == nil)
            }.padding(.top, 12)
        } label: { Label("Session Log", systemImage: "text.alignleft").font(.callout) }
        .foregroundStyle(.secondary)
    }}
