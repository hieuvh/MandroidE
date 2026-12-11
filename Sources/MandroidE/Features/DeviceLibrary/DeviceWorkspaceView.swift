import MandroidCore
import SwiftUI

struct DeviceWorkspaceView: View {
    @Bindable var model: AppModel
    private var hasPlayer: Bool { model.session.state != .stopped && !model.isDisplayDetached }
    private var inspectorBinding: Binding<Bool> {
        Binding(get: { hasPlayer && model.showInspector }, set: { shown in
            if shown { model.navigation.select(model.navigation.section == .overview ? .tools : model.navigation.section, whileRunning: true) }
            else if hasPlayer { model.navigation.closeInspector() }
            else { model.navigation.inspectorPresented = false }
            model.videoView.releaseInput()
        })
    }
    var body: some View {
        VStack(spacing: 0) {
            if let profile = model.selected {
                WorkspaceHeader(model: model, profile: profile)
                WorkspaceTabs(model: model)
                if model.isWorking || model.notice != nil { WorkspaceFeedback(model: model).padding(.horizontal, 24).padding(.top, 12) }
                if hasPlayer {
                    // This branch stays mounted across tab changes; no second display stream is created.
                    EmbeddedPlayerView(model: model).padding(.top, 12)
                } else {
                    ScrollView {
                        WorkspaceSectionContent(model: model, profile: profile, section: model.navigation.section)
                            .padding(AppTheme.Space.page)
                            .frame(maxWidth: 1000, alignment: .leading).frame(maxWidth: .infinity)
                    }
                }
            } else {
                ContentUnavailableView {
                    Label("Chưa có máy ảo", systemImage: "iphone.gen3")
                } description: {
                    Text("Tạo thiết bị Android đầu tiên hoặc khôi phục từ bản sao lưu.")
                } actions: {
                    Button("Thêm máy ảo") { model.showNewDevice = true }.buttonStyle(PrimaryActionStyle()).disabled(model.isWorking)
                    Button("Khôi phục bản sao lưu…") { model.chooseRestore() }.disabled(!model.canManageArchives)
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(AppTheme.background)
        .inspector(isPresented: inspectorBinding) {
            if let profile = model.selected {
                VStack(spacing: 0) {
                    HStack {
                        Text(model.navigation.section.title).font(.headline)
                        Spacer()
                        Button { model.navigation.closeInspector() } label: { Image(systemName: "xmark") }
                            .buttonStyle(.borderless).help("Đóng bảng công cụ").accessibilityLabel("Đóng bảng công cụ")
                    }.padding(20)
                    Divider()
                    ScrollView {
                        WorkspaceSectionContent(model: model, profile: profile, section: model.navigation.section)
                            .padding(20)
                    }
                }.inspectorColumnWidth(min: 340, ideal: 400, max: 520)
            }
        }
        .onChange(of: model.isDisplayDetached) { _, detached in
            model.navigation.select(model.navigation.section, whileRunning: model.session.state != .stopped && !detached)
        }
    }
}

private struct WorkspaceHeader: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    private var title: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(profile.name).font(AppTheme.TypeStyle.title).lineLimit(1).help(profile.name)
            Text("\(profile.androidVersion.title) · \(profile.imageFlavor.title)")
                .font(.callout).foregroundStyle(.secondary).lineLimit(1)
                .help("\(profile.androidVersion.title) · \(profile.imageFlavor.title)")
        }
    }
    private var status: some View {
        StatusBadge(title: model.session.profileID == profile.id ? model.session.state.label : "Đã tắt",
                    symbol: model.selectedIsRunning ? "checkmark.circle" : "circle",
                    tone: model.selectedIsRunning ? .success : .neutral).fixedSize()
    }
    private var management: some View {
        Menu { DeviceManagementMenu(model: model, profile: profile) } label: { Image(systemName: "ellipsis") }
            .menuStyle(.borderlessButton).fixedSize().help("Quản lý thiết bị").accessibilityLabel("Quản lý thiết bị")
    }
    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 16) {
                title.fixedSize(horizontal: true, vertical: false)
                Spacer(minLength: 8)
                status
                management
            }
            VStack(alignment: .leading, spacing: 12) {
                title
                HStack { status; Spacer(minLength: 8); management }
            }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(.horizontal, 32).padding(.top, 26).padding(.bottom, 20)
    }
}

private struct WorkspaceTabs: View {
    @Bindable var model: AppModel
    var body: some View {
        ViewThatFits(in: .horizontal) {
            tabRow
            HStack {
                Menu {
                    ForEach(WorkspaceSection.allCases) { section in
                        Button { model.navigate(to: section) } label: {
                            if model.navigation.section == section { Label(section.title, systemImage: "checkmark") }
                            else { Text(section.title) }
                        }
                    }
                } label: {
                    Text(model.navigation.section.title).font(.body.weight(.semibold)).padding(.vertical, 12)
                        .overlay(alignment: .bottom) { Rectangle().fill(AppTheme.accent).frame(height: 2) }
                }.menuStyle(.borderlessButton).fixedSize().accessibilityLabel("Khu vực làm việc")
                    .accessibilityValue(model.navigation.section.title)
                Spacer(minLength: 0)
            }
        }.padding(.horizontal, 32).overlay(alignment: .bottom) { Divider().padding(.horizontal, 32) }
    }
    private var tabRow: some View {
        HStack(spacing: 24) {
            ForEach(WorkspaceSection.allCases) { section in
                Button { model.navigate(to: section) } label: {
                    Text(section.title).font(.body.weight(model.navigation.section == section ? .semibold : .regular))
                        .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        .foregroundStyle(model.navigation.section == section ? Color.primary : .secondary)
                        .padding(.vertical, 12)
                        .overlay(alignment: .bottom) {
                            if model.navigation.section == section { Rectangle().fill(AppTheme.accent).frame(height: 2) }
                        }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityValue(model.navigation.section == section ? "Đã chọn" : "")
            }
            Spacer(minLength: 0)
        }
    }
}

struct WorkspaceSectionContent: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    let section: WorkspaceSection
    var body: some View {
        VStack(alignment: .leading, spacing: 24) {
            switch section {
            case .overview: DeviceOverviewView(model: model, profile: profile)
            case .configuration: DeviceSettingsView(model: model, profile: profile)
            case .controls: ControlsWorkspaceView(model: model, profile: profile)
            case .tools: ToolsWorkspaceView(model: model, profile: profile)
            }
        }.frame(maxWidth: .infinity, alignment: .leading)
    }
}

private struct WorkspaceFeedback: View {
    @Bindable var model: AppModel
    private var progressTitle: String? {
        model.installProgress?.message ?? model.archiveProgress?.message ?? model.activeOperation?.title
    }
    private var progressFraction: Double? {
        model.installProgress?.fraction ?? model.archiveProgress?.fraction
    }
    var body: some View {
        VStack(spacing: 8) {
            if let title = progressTitle {
                OperationProgressView(title: title, fraction: progressFraction, cancel: { model.cancel() })
            }
            if let notice = model.notice {
                HStack(alignment: .top) {
                    InlineNotice(message: notice)
                    Button { model.notice = nil } label: { Image(systemName: "xmark") }.buttonStyle(.borderless)
                        .help("Ẩn thông báo").accessibilityLabel("Ẩn thông báo").padding(.top, 12)
                }
            }
        }
    }
}
