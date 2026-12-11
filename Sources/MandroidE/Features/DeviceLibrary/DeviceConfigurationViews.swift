import MandroidCore
import SwiftUI

struct DeviceConfigurationFields: View {
    @Binding var hardware: DeviceHardware
    @Binding var memoryMB: Int
    @Binding var cpuCount: Int
    var storageLocked = false
    var showsPreset = true
    private var preset: DevicePreset {
        DevicePreset.allCases.first { value in
            guard var candidate = value.hardware else { return false }
            if storageLocked { candidate.dataDiskGB = hardware.dataDiskGB }
            return candidate == hardware && value.memoryMB == memoryMB && value.cpuCount == cpuCount
        } ?? .custom
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsPreset {
            Picker("Mẫu thiết bị", selection: Binding(get: { preset }, set: { value in
                guard var next = value.hardware else { return }
                if storageLocked { next.dataDiskGB = hardware.dataDiskGB }
                hardware = next; memoryMB = value.memoryMB; cpuCount = value.cpuCount
            })) {
                ForEach(DevicePreset.allCases) { Text($0.title).tag($0) }
            }
            }
            VStack(alignment: .leading, spacing: 12) {
                Stepper("RAM: \(ByteCountFormatter.string(fromByteCount: Int64(memoryMB) * 1_048_576, countStyle: .memory))", value: $memoryMB, in: 1024...16384, step: 512)
                Stepper("CPU: \(cpuCount) nhân", value: $cpuCount, in: 1...16)
            }
            HStack(spacing: 14) {
                number("Rộng (px)", value: $hardware.width)
                number("Cao (px)", value: $hardware.height)
                number("DPI", value: $hardware.density)
            }
            VStack(alignment: .leading, spacing: 10) {
                Picker("Lưu trữ tối đa", selection: $hardware.dataDiskGB) {
                    ForEach(Array(Set([6, 8, 16, 32, 64, 128, hardware.dataDiskGB])).sorted(), id: \.self) { Text("\($0) GB").tag($0) }
                }.disabled(storageLocked)
                Button("Đổi rộng / cao", systemImage: "arrow.triangle.swap") {
                    let width = hardware.width; hardware.width = hardware.height; hardware.height = width
                }
            }
            Text(storageLocked ? "Lưu trữ đã được tạo. Tạo máy mới để chọn dung lượng khác; RAM, CPU, màn hình và DPI vẫn đổi được khi máy đã tắt." : "Dung lượng lưu trữ chỉ đổi trước lần khởi động đầu. Ảnh đĩa có thể dùng ít dung lượng thực hơn mức tối đa.")
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("Mac này: \(ProcessInfo.processInfo.activeProcessorCount) nhân CPU · \(ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory)) RAM")
                .font(.caption2).foregroundStyle(.secondary)
        }
    }
    private func number(_ title: String, value: Binding<Int>) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            TextField(title, value: value, format: .number.grouping(.never)).textFieldStyle(.roundedBorder).accessibilityLabel(title)
        }
    }
}

struct HardwareSettingsView: View {
    @Bindable var model: AppModel
    let profile: DeviceProfile
    @State private var hardware: DeviceHardware
    @State private var memoryMB: Int
    @State private var cpuCount: Int
    init(model: AppModel, profile: DeviceProfile) {
        self.model = model; self.profile = profile
        _hardware = State(initialValue: profile.hardware); _memoryMB = State(initialValue: profile.memoryMB); _cpuCount = State(initialValue: profile.cpuCount)
    }
    private var candidate: DeviceProfile {
        var updated = profile; updated.hardware = hardware; updated.memoryMB = memoryMB; updated.cpuCount = cpuCount
        return updated
    }
    private var validation: String? {
        do { _ = try candidate.validated(); return nil } catch { return error.localizedDescription }
    }
    private var changed: Bool { hardware != profile.hardware || memoryMB != profile.memoryMB || cpuCount != profile.cpuCount }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            DeviceConfigurationFields(hardware: $hardware, memoryMB: $memoryMB, cpuCount: $cpuCount, storageLocked: model.storageLocked(profile))
                .disabled(model.configurationLocked)
            if let validation { Text(validation).font(.caption).foregroundStyle(.orange) }
            HStack {
                Text(model.configurationLocked ? "Tắt máy để đổi cấu hình phần cứng." : "Áp dụng ở lần khởi động tiếp theo.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Áp dụng cấu hình") { _ = model.update(candidate) }
                    .disabled(model.configurationLocked || !changed || validation != nil)
            }
        }
        .onChange(of: profile.hardware) { _, value in hardware = value }
        .onChange(of: profile.memoryMB) { _, value in memoryMB = value }
        .onChange(of: profile.cpuCount) { _, value in cpuCount = value }
    }
}
