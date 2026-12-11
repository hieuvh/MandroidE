import Foundation
import MandroidCore
import Observation

@MainActor @Observable final class DeviceLibraryModel {
    var profiles: [DeviceProfile] = []
    var selectedID: UUID?
    var installedRuntimes: Set<RuntimeKey> = []
    var magiskProfiles: Set<UUID> = []
    var showNewDevice = false
    var deviceToDelete: DeviceProfile?
}

@MainActor @Observable final class ProvisioningModel {
    var installProgress: InstallProgress?
    var pendingPlan: RuntimePlan?
    var showLicenses = false
    var pendingProvisionID: UUID?
}

@MainActor @Observable final class PlayerModel {
    var isDisplayDetached = false
    var hoveredTool: String?
    var activeDisplayMode: EmulatorDisplayMode = .embedded
    var videoRenderError: String?
    var isEditingGameControls = false
    var isPointerCaptured = false
}

@MainActor @Observable final class ToolsModel {
    var fridaVersion = ""
    var showLog = false
}

@MainActor @Observable final class ArchivesModel {
    var archiveProgress: DeviceArchiveProgress?
    var deviceToClone: DeviceProfile?
    var pendingRestore: PendingDeviceRestore?
}

enum WorkspaceSection: String, CaseIterable, Identifiable {
    case overview, configuration, controls, tools
    var id: Self { self }
    var title: String {
        switch self {
        case .overview: "Tổng quan"
        case .configuration: "Cấu hình"
        case .controls: "Điều khiển"
        case .tools: "Công cụ"
        }
    }
}

/// Navigation never owns the Android session. Opening a tool keeps the player mounted.
@MainActor @Observable final class WorkspaceNavigation {
    var section: WorkspaceSection = .overview
    var inspectorPresented = false
    func select(_ section: WorkspaceSection, whileRunning: Bool) {
        self.section = section
        inspectorPresented = whileRunning && section != .overview
    }
    func closeInspector() {
        inspectorPresented = false
        section = .overview
    }
    func sessionStopped() { inspectorPresented = false }
}

struct AppOperation {
    enum Kind {
        case device, provisioning, player, tools, archive
        var title: String {
            switch self {
            case .device: "Đang cập nhật thiết bị…"
            case .provisioning: "Đang chuẩn bị Android…"
            case .player: "Đang kết nối Android…"
            case .tools: "Đang xử lý…"
            case .archive: "Đang xử lý dữ liệu máy…"
            }
        }
    }
    let kind: Kind
    let profileID: UUID?
    var message: String?
    var title: String { message ?? kind.title }
}
