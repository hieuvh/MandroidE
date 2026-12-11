import MandroidCore
import SwiftUI

struct DeviceOverviewView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            if !model.runtimeReady { RuntimeSetupView(model: model) }
            HStack(spacing: 26) {
                Image(systemName: "iphone.gen3").font(.system(size: 64, weight: .light))
                    .foregroundStyle(AppTheme.accent).frame(width: 84, height: 140).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 10) {
                    Text(model.isDisplayDetached ? "Android Is in a Separate Window" : "Your Android Workspace").font(.title2.weight(.semibold))
                    Text(model.isDisplayDetached
                         ? "Your device continues running with its current data and session."
                         : "\(profile.imageFlavor == .googlePlay ? "Google Play and your apps" : "Android apps and tools") in a dedicated workspace.")
                        .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if model.isDisplayDetached {
                        ViewThatFits(in: .horizontal) {
                            HStack { detachedActions }
                            VStack(alignment: .leading) { detachedActions }
                        }
                    } else {
                        Button { model.start() } label: { Label("Start", systemImage: "play.fill") }
                            .buttonStyle(PrimaryActionStyle())
                            .disabled(!model.runtimeReady || model.isWorking || model.session.state != .stopped)
                            .help(model.runtimeReady ? "Start the selected device · ⌘R" : "Set up Android before starting")
                    }
                }
                Spacer(minLength: 0)
            }.sectionSurface()
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), alignment: .leading)], alignment: .leading, spacing: 16) {
                spec("Version", profile.androidVersion.title)
                spec("Memory", "\(ByteCountFormatter.string(fromByteCount: Int64(profile.memoryMB) * 1_048_576, countStyle: .memory)) RAM")
                spec("Processor", "\(profile.cpuCount) CPU")
                spec("Maximum storage", "\(profile.hardware.dataDiskGB) GB")
            }.padding(.vertical, 4)
            Divider()
            HStack {
                SectionHeading(title: "Make It Yours")
                Spacer()
                Button("View Configuration →") { model.navigate(to: .configuration) }.buttonStyle(.link)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220))], spacing: 12) {
                ShortcutCard(title: "Game Controls", subtitle: "Map keyboard and mouse controls for each game.", symbol: "gamecontroller") { model.navigate(to: .controls) }
                ShortcutCard(title: "Android Tools", subtitle: "ADB, root, Frida, and backups in one place.", symbol: "terminal") { model.navigate(to: .tools) }
            }
            HStack {
                Label("Each device stores its data separately.", systemImage: "checkmark.shield").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Session Log →") { model.showLog = true; model.navigate(to: .tools) }.buttonStyle(.link).font(.caption)
            }
            if profile.imageFlavor == .aosp {
                HStack {
                    Text("Need the Play Store? Create a Google Play device with its own data.").font(.callout).foregroundStyle(.secondary)
                    Spacer()
                    Button("Add Google Play Device") { model.showNewDevice = true }.disabled(model.isWorking)
                }
            }
        }
    }
    private var detachedActions: some View {
        Group {
            Button("Show Android Window") { model.detachDisplay() }.buttonStyle(PrimaryActionStyle())
            Button("Dock") { model.attachDisplay() }
        }
    }
    private func spec(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.body.weight(.medium))
        }.accessibilityElement(children: .combine)
    }
}
