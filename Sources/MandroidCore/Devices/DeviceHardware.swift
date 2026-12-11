import Foundation

public struct DeviceHardware: Codable, Equatable, Sendable {
    public var width: Int
    public var height: Int
    public var density: Int
    public var dataDiskGB: Int
    public init(width: Int = 1080, height: Int = 1920, density: Int = 420, dataDiskGB: Int = 6) {
        self.width = width; self.height = height; self.density = density; self.dataDiskGB = dataDiskGB
    }
    public func validate() throws {
        guard (320...3840).contains(width), (320...3840).contains(height), width.isMultiple(of: 2), height.isMultiple(of: 2),
              (120...640).contains(density), (6...128).contains(dataDiskGB) else {
            throw MandroidError.message("Display dimensions must be even numbers from 320 to 3840 pixels, DPI from 120 to 640, and storage from 6 to 128 GB.")
        }
    }
}

public enum DevicePreset: String, CaseIterable, Identifiable, Sendable {
    case custom, compactPhone, fullHDPhone, tablet, gaming
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .custom: "Custom"
        case .compactPhone: "HD Phone · 720 × 1280"
        case .fullHDPhone: "Full HD Phone · 1080 × 1920"
        case .tablet: "Tablet · 1920 × 1200"
        case .gaming: "Landscape Gaming · 1280 × 720"
        }
    }
    public var hardware: DeviceHardware? {
        switch self {
        case .custom: nil
        case .compactPhone: DeviceHardware(width: 720, height: 1280, density: 320, dataDiskGB: 8)
        case .fullHDPhone: DeviceHardware(width: 1080, height: 1920, density: 420, dataDiskGB: 16)
        case .tablet: DeviceHardware(width: 1920, height: 1200, density: 240, dataDiskGB: 16)
        case .gaming: DeviceHardware(width: 1280, height: 720, density: 240, dataDiskGB: 32)
        }
    }
    public var memoryMB: Int { self == .compactPhone ? 2048 : 4096 }
    public var cpuCount: Int { self == .compactPhone ? 2 : 4 }
}

public enum DeviceStorage {
    public static func partitionBytes(_ value: String) -> Int64? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        for (suffix, multiplier): (String, Int64) in [("GB", 1 << 30), ("G", 1 << 30), ("MB", 1 << 20), ("M", 1 << 20), ("KB", 1 << 10), ("K", 1 << 10), ("B", 1)] {
            if text.hasSuffix(suffix) {
                guard let number = Int64(text.dropLast(suffix.count)), number >= 0 else { return nil }
                let result = number.multipliedReportingOverflow(by: multiplier)
                return result.overflow ? nil : result.partialValue
            }
        }
        return Int64(text)
    }
    public static func hasUserData(profile: DeviceProfile, paths: RuntimePaths) -> Bool {
        let directory = paths.avds.appendingPathComponent(profile.avdName + ".avd")
        return ["userdata-qemu.img", "userdata-qemu.img.qcow2"].contains { FileManager.default.fileExists(atPath: directory.appendingPathComponent($0).path) }
    }
}
