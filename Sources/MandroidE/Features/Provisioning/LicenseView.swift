import MandroidCore
import SwiftUI

struct LicenseView: View {
    let plan: RuntimePlan
    @Bindable var model: AppModel
    @State private var accepted = false
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Set Up \((try? plan.androidVersion())?.title ?? "Android") · \((try? plan.imageFlavor())?.title ?? "")").font(.title2.bold())
            Text("Download approximately \(ByteCountFormatter.string(fromByteCount: plan.downloadSize, countStyle: .file)) from Google. Runtimes are stored in the MandroidE data folder.")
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
            Toggle("I have read and agree to the SDK terms above.", isOn: $accepted)
            HStack {
                Link("Android SDK Website", destination: URL(string: "https://developer.android.com/studio#terms-and-conditions")!)
                Spacer()
                Button("Not Now") { model.showLicenses = false; model.pendingPlan = nil; model.pendingProvisionID = nil }
                Button("Agree and Install") { model.acceptAndInstall() }
                    .buttonStyle(.borderedProminent).disabled(!accepted)
            }
        }.padding(28).frame(width: 660).tint(AppTheme.accent)
    }
}

