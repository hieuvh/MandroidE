import MandroidCore
import SwiftUI

struct LicenseView: View {
    let plan: RuntimePlan
    @Bindable var model: AppModel
    @State private var accepted = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Thiết lập \((try? plan.androidVersion())?.title ?? "Android") · \((try? plan.imageFlavor())?.title ?? "")").font(.title2.bold())
            Text("Tải khoảng \(ByteCountFormatter.string(fromByteCount: plan.downloadSize, countStyle: .file)) từ Google. Runtime được lưu riêng trong thư mục dữ liệu MandroidE.")
                .foregroundStyle(.secondary)
            ForEach(plan.packages) { package in
                HStack {
                    Text(package.name)
                    Spacer()
                    Text(package.revision).monospaced()
                }.font(.callout)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(plan.licenses) { license in
                        Text(license.id).font(.headline)
                        Text(license.text).font(.callout).textSelection(.enabled)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(12)
            }.frame(height: 250).background(.black.opacity(0.2), in: RoundedRectangle(cornerRadius: 8))
            Toggle("Tôi đã đọc và đồng ý với các điều khoản SDK ở trên.", isOn: $accepted)
            HStack {
                Link("Trang Android SDK", destination: URL(string: "https://developer.android.com/studio#terms-and-conditions")!)
                Spacer()
                Button("Để sau") { model.showLicenses = false; model.pendingPlan = nil; model.pendingProvisionID = nil }
                Button("Đồng ý và cài đặt") { model.acceptAndInstall() }
                    .buttonStyle(.borderedProminent).disabled(!accepted)
            }
        }.padding(28).frame(width: 660).tint(AppTheme.accent)
    }
}

