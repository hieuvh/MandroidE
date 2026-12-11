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
            Picker("Device preset", selection: Binding(get: { preset }, set: { value in
                guard var next = value.hardware else { return }
                if storageLocked { next.dataDiskGB = hardware.dataDiskGB }
                hardware = next; memoryMB = value.memoryMB; cpuCount = value.cpuCount
            })) {
                ForEach(DevicePreset.allCases) { Text($0.title).tag($0) }
            }
            }
            VStack(alignment: .leading, spacing: 12) {
                Stepper("RAM: \(ByteCountFormatter.string(fromByteCount: Int64(memoryMB) * 1_048_576, countStyle: .memory))", value: $memoryMB, in: 1024...16384, step: 512)
                Stepper("CPU: \(cpuCount) cores", value: $cpuCount, in: 1...16)
            }
            HStack(spacing: 14) {
                number("Width (px)", value: $hardware.width)
                number("Height (px)", value: $hardware.height)
                number("DPI", value: $hardware.density)
            }
            VStack(alignment: .leading, spacing: 10) {
                Picker("Maximum storage", selection: $hardware.dataDiskGB) {
                    ForEach(Array(Set([6, 8, 16, 32, 64, 128, hardware.dataDiskGB])).sorted(), id: \.self) { Text("\($0) GB").tag($0) }
                }.disabled(storageLocked)
                Button("Swap width / height", systemImage: "arrow.triangle.swap") {
                    let width = hardware.width; hardware.width = hardware.height; hardware.height = width
                }
            }
            Text(storageLocked ? "Storage has already been created. Create a new device to choose a different capacity. RAM, CPU, display size, and DPI can still be changed while the device is stopped." : "Storage capacity can only be changed before the first boot. Disk images may use less physical space than their maximum capacity.")
                .font(.caption2).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Text("This Mac: \(ProcessInfo.processInfo.activeProcessorCount) CPU cores · \(ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory)) RAM")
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
                Text(model.configurationLocked ? "Stop the device to change its hardware configuration." : "Applies on the next boot.").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("Apply Configuration") { _ = model.update(candidate) }
                    .disabled(model.configurationLocked || !changed || validation != nil)
            }
        }
        .onChange(of: profile.hardware) { _, value in hardware = value }
        .onChange(of: profile.memoryMB) { _, value in memoryMB = value }
        .onChange(of: profile.cpuCount) { _, value in cpuCount = value }
    }
}
