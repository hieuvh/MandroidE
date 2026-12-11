import AppKit
import MandroidCore
import Observation

/// Composition root. Feature models own presentation state; actions live beside their feature.
@MainActor @Observable
final class AppModel {
    let library = DeviceLibraryModel()
    let provisioning = ProvisioningModel()
    let player = PlayerModel()
    let tools = ToolsModel()
    let archives = ArchivesModel()
    let navigation = WorkspaceNavigation()
    let paths: RuntimePaths
    let session: EmulatorSession
    let display: AndroidDisplaySession
    let frida: FridaSession
    let capturePolicy: ScreenCapturePolicy
    let deviceArchives: DeviceArchiveService
    @ObservationIgnored var videoView: AndroidVideoView!
    @ObservationIgnored var displayWindow: DetachedDisplayWindow?
    @ObservationIgnored private var dataLock: RuntimeDataLock?
    @ObservationIgnored var operation: Task<Void, Never>?
    var activeOperation: AppOperation?
    var errorMessage: String?
    var notice: String?
    var startupFailure: String?

    init(paths: RuntimePaths = RuntimePaths()) {
        self.paths = paths
        session = EmulatorSession(paths: paths)
        display = AndroidDisplaySession(paths: paths)
        frida = FridaSession(paths: paths)
        capturePolicy = ScreenCapturePolicy(paths: paths)
        deviceArchives = DeviceArchiveService(paths: paths)
        videoView = AndroidVideoView(display: display) { [weak self] message in
            if self?.videoRenderError == nil { self?.videoRenderError = message }
        }
        videoView.onToggleGameControls = { [weak self] in self?.toggleGameControls() }
        videoView.onTogglePointerCapture = { [weak self] in self?.togglePointerCapture() }
        videoView.onPointerCaptureChanged = { [weak self] captured in self?.isPointerCaptured = captured }
        display.onClipboard = { text in
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(text, forType: .string)
        }
        do {
            dataLock = try RuntimeDataLock(paths: paths)
            let recoveryMessages = try RuntimeRecovery.recover(paths: paths)
            recoveryMessages.forEach { session.appendLog($0) }
            if !recoveryMessages.isEmpty { notice = recoveryMessages.joined(separator: "\n") }
            refreshRuntimes()
            profiles = try ProfileStore(paths: paths).load()
            selectedID = profiles.first(where: { $0.imageFlavor == .googlePlay })?.id ?? profiles.first?.id
            magiskProfiles = Set(profiles.filter { MagiskInstallation.isInstalled(paths: paths, profile: $0) }.map(\.id))
        } catch { startupFailure = error.localizedDescription; errorMessage = error.localizedDescription }
    }

    var profiles: [DeviceProfile] {
        get { library.profiles }
        set { library.profiles = newValue }
    }
    var selectedID: UUID? {
        get { library.selectedID }
        set { library.selectedID = newValue }
    }
    var installedRuntimes: Set<RuntimeKey> {
        get { library.installedRuntimes }
        set { library.installedRuntimes = newValue }
    }
    var magiskProfiles: Set<UUID> {
        get { library.magiskProfiles }
        set { library.magiskProfiles = newValue }
    }
    var showNewDevice: Bool {
        get { library.showNewDevice }
        set { library.showNewDevice = newValue }
    }
    var deviceToDelete: DeviceProfile? {
        get { library.deviceToDelete }
        set { library.deviceToDelete = newValue }
    }
    var installProgress: InstallProgress? {
        get { provisioning.installProgress }
        set { provisioning.installProgress = newValue }
    }
    var pendingPlan: RuntimePlan? {
        get { provisioning.pendingPlan }
        set { provisioning.pendingPlan = newValue }
    }
    var showLicenses: Bool {
        get { provisioning.showLicenses }
        set { provisioning.showLicenses = newValue }
    }
    var pendingProvisionID: UUID? {
        get { provisioning.pendingProvisionID }
        set { provisioning.pendingProvisionID = newValue }
    }
    var isDisplayDetached: Bool {
        get { player.isDisplayDetached }
        set { player.isDisplayDetached = newValue }
    }
    var hoveredTool: String? {
        get { player.hoveredTool }
        set { player.hoveredTool = newValue }
    }
    var activeDisplayMode: EmulatorDisplayMode {
        get { player.activeDisplayMode }
        set { player.activeDisplayMode = newValue }
    }
    var videoRenderError: String? {
        get { player.videoRenderError }
        set { player.videoRenderError = newValue }
    }
    var isEditingGameControls: Bool {
        get { player.isEditingGameControls }
        set { player.isEditingGameControls = newValue }
    }
    var isPointerCaptured: Bool {
        get { player.isPointerCaptured }
        set { player.isPointerCaptured = newValue }
    }
    var archiveProgress: DeviceArchiveProgress? {
        get { archives.archiveProgress }
        set { archives.archiveProgress = newValue }
    }
    var deviceToClone: DeviceProfile? {
        get { archives.deviceToClone }
        set { archives.deviceToClone = newValue }
    }
    var pendingRestore: PendingDeviceRestore? {
        get { archives.pendingRestore }
        set { archives.pendingRestore = newValue }
    }
    var fridaVersion: String {
        get { tools.fridaVersion }
        set { tools.fridaVersion = newValue }
    }
    var showLog: Bool {
        get { tools.showLog }
        set { tools.showLog = newValue }
    }
    var showInspector: Bool {
        get { navigation.inspectorPresented }
        set { navigation.inspectorPresented = newValue }
    }
    var workStatus: String? {
        get { activeOperation?.message }
        set { activeOperation?.message = newValue }
    }
    var isWorking: Bool { activeOperation != nil }
    var selected: DeviceProfile? { profiles.first { $0.id == selectedID } }
    var selectedHasMagisk: Bool { selectedID.map { magiskProfiles.contains($0) } ?? false }
    var runtimeReady: Bool { selected.map { installedRuntimes.contains(RuntimeKey(version: $0.androidVersion, flavor: $0.imageFlavor)) } ?? false }
    var selectedIsRunning: Bool { selectedID != nil && session.profileID == selectedID && session.state == .running }
    var configurationLocked: Bool { isWorking || session.profileID == selectedID }
    var canManageArchives: Bool { startupFailure == nil && !isWorking && session.state == .stopped }
    var canCapturePointer: Bool {
        selectedIsRunning && display.state == .streaming && activeDisplayMode == .embedded &&
        selected?.gameControls.enabled == true && !isEditingGameControls && !isWorking
    }
    func navigate(to section: WorkspaceSection) {
        videoView.releaseInput()
        navigation.select(section, whileRunning: session.state != .stopped && !isDisplayDetached)
    }
    func cancel() { operation?.cancel() }
    func perform(kind: AppOperation.Kind = .tools, _ work: @escaping @MainActor () async throws -> Void) {
        guard startupFailure == nil else { errorMessage = startupFailure; return }
        guard !isWorking else { return }
        videoView.releaseInput()
        activeOperation = AppOperation(kind: kind, profileID: selectedID)
        notice = nil
        operation = Task {
            defer { self.activeOperation = nil; self.operation = nil }
            do { try await work() }
            catch is CancellationError { self.session.appendLog("Operation cancelled.") }
            catch {
                if !Task.isCancelled {
                    if error is RuntimeRecoveryError { self.startupFailure = error.localizedDescription }
                    self.errorMessage = error.localizedDescription
                    self.session.appendLog("Error: \(error.localizedDescription)")
                }
            }
        }
    }
    func shutdown() async {
        videoView.releaseInput()
        operation?.cancel()
        await operation?.value
        try? await frida.stop()
        await capturePolicy.stop()
        await display.stop()
        attachDisplay()
        await session.stop()
    }
}
