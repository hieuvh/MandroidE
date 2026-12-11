import Foundation
import MandroidCore

/// A value draft keeps validation and preset selection independent of views or a live runtime.
struct DeviceCreationDraft {
    var name = "Android 15 Google Play"
    var version: AndroidVersion = .android15 {
        didSet { if name == Self.defaultName(version: oldValue, flavor: flavor) { name = Self.defaultName(version: version, flavor: flavor) } }
    }
    var flavor: SystemImageFlavor = .googlePlay {
        didSet { if name == Self.defaultName(version: version, flavor: oldValue) { name = Self.defaultName(version: version, flavor: flavor) } }
    }
    var hardware = DevicePreset.fullHDPhone.hardware ?? DeviceHardware()
    var memoryMB = DevicePreset.fullHDPhone.memoryMB
    var cpuCount = DevicePreset.fullHDPhone.cpuCount
    // Preserve the existing root and capture defaults; both choices stay visible in the form.
    var automaticRoot = true
    var disableSecureFlag = true
    var launchImmediately = true
    var preset: DevicePreset {
        DevicePreset.allCases.first { $0.hardware == hardware && $0.memoryMB == memoryMB && $0.cpuCount == cpuCount } ?? .custom
    }
    mutating func selectPreset(_ preset: DevicePreset) {
        guard let hardware = preset.hardware else { return }
        self.hardware = hardware
        memoryMB = preset.memoryMB
        cpuCount = preset.cpuCount
    }
    var profile: DeviceProfile {
        DeviceProfile(name: name.trimmingCharacters(in: .whitespacesAndNewlines), memoryMB: memoryMB, cpuCount: cpuCount,
                      rootEnabled: automaticRoot && flavor == .aosp, imageFlavor: flavor, androidVersion: version,
                      automaticRoot: automaticRoot, disableSecureFlag: disableSecureFlag, hardware: hardware)
    }
    var validationMessage: String? {
        do { _ = try profile.validated(); return nil } catch { return error.localizedDescription }
    }
    private static func defaultName(version: AndroidVersion, flavor: SystemImageFlavor) -> String {
        "\(version.title) \(flavor == .googlePlay ? "Google Play" : "AOSP")"
    }
}
