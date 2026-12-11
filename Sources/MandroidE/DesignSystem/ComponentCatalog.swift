import SwiftUI

struct ComponentCatalog: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                SectionHeading(title: "MandroidE · Design system", subtitle: "Semantic colors, native controls, and shared states.")
                HStack {
                    StatusBadge(title: "Stopped")
                    StatusBadge(title: "Running", symbol: "checkmark.circle", tone: .success)
                    StatusBadge(title: "Unverified", symbol: "exclamationmark.circle", tone: .warning)
                    StatusBadge(title: "Disconnected", symbol: "xmark.circle", tone: .error)
                }
                InlineNotice(message: "Hardware changes apply on the next boot.")
                OperationProgressView(title: "Downloading Android · 1.2 GB / 2.3 GB", fraction: 0.52, cancel: {})
                HStack {
                    Button("Start") {}.buttonStyle(PrimaryActionStyle())
                    Button("Start") {}.buttonStyle(PrimaryActionStyle()).disabled(true)
                    Button("Secondary") {}
                    Button("Delete Device…", role: .destructive) {}
                }
                ShortcutCard(title: "Game Controls", subtitle: "Map keyboard and mouse controls for each game.", symbol: "gamecontroller", action: {})
                ContentUnavailableView("No Devices Yet", systemImage: "iphone.gen3", description: Text("Create your first Android device to get started."))
            }.padding(32)
        }.frame(width: 760, height: 600).tint(AppTheme.accent)
    }
}

#Preview("Light") { ComponentCatalog().environment(\.colorScheme, .light) }
#Preview("Dark") { ComponentCatalog().environment(\.colorScheme, .dark) }
