import Foundation

public enum MandroidError: LocalizedError, Sendable {
    case message(String)
    public var errorDescription: String? {
        switch self { case .message(let text): text }
    }
}

public enum HostArchitecture: String, Sendable {
    case arm64, intel
    public static var current: Self {
        #if arch(arm64)
        .arm64
        #else
        .intel
        #endif
    }
    public var archiveName: String { self == .arm64 ? "aarch64" : "x64" }
    public var androidABI: String { self == .arm64 ? "arm64-v8a" : "x86_64" }
    public var displayName: String { self == .arm64 ? "Apple Silicon" : "Intel" }
}

public enum AndroidVersion: Int, Codable, CaseIterable, Identifiable, Sendable {
    case android12 = 31, android12L = 32, android13 = 33, android14 = 34, android15 = 35
    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .android12: "Android 12"
        case .android12L: "Android 12L"
        case .android13: "Android 13"
        case .android14: "Android 14"
        case .android15: "Android 15"
        }
    }
}

public struct RuntimeKey: Hashable, Sendable {
    public let version: AndroidVersion
    public let flavor: SystemImageFlavor
    public init(version: AndroidVersion, flavor: SystemImageFlavor) { self.version = version; self.flavor = flavor }
    public static var all: [Self] { AndroidVersion.allCases.flatMap { version in SystemImageFlavor.allCases.map { Self(version: version, flavor: $0) } } }
}

public enum SystemImageFlavor: String, Codable, CaseIterable, Identifiable, Sendable {
    case googlePlay = "google_apis_playstore"
    case aosp = "default"
    public var id: String { rawValue }
    public var title: String { self == .googlePlay ? "Google Play" : "AOSP · Root ADB" }
    public var tagDisplay: String { self == .googlePlay ? "Google Play" : "Default Android System Image" }
    public var supportsRoot: Bool { self == .aosp }
    public var minimumFreeGB: Int { self == .googlePlay ? 12 : 8 }
    public func packageID(architecture: HostArchitecture = .current, version: AndroidVersion = .android15) -> String {
        "system-images;android-\(version.rawValue);\(rawValue);\(architecture.androidABI)"
    }
}

public struct RuntimePaths: Sendable {
    public let root: URL
    public init(root: URL? = nil) {
        self.root = root ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MandroidE", isDirectory: true)
    }
    public var sdk: URL { root.appendingPathComponent("sdk") }
    public var avds: URL { root.appendingPathComponent("avd") }
    public var logs: URL { root.appendingPathComponent("logs") }
    public var adb: URL { sdk.appendingPathComponent("platform-tools/adb") }
    public var emulator: URL { sdk.appendingPathComponent("emulator/emulator") }
    public var profiles: URL { root.appendingPathComponent("devices.json") }
    public var installationReceipt: URL { root.appendingPathComponent("runtime-receipt.json") }
    public func installationReceipt(for flavor: SystemImageFlavor, version: AndroidVersion = .android15) -> URL {
        if version == .android15 { return flavor == .aosp ? installationReceipt : root.appendingPathComponent("runtime-receipt-google-play.json") }
        return root.appendingPathComponent("runtime-receipt-\(version.rawValue)-\(flavor.rawValue).json")
    }
    public func image(flavor: SystemImageFlavor = .aosp, architecture: HostArchitecture = .current, version: AndroidVersion = .android15) -> URL {
        sdk.appendingPathComponent("system-images/android-\(version.rawValue)/\(flavor.rawValue)/\(architecture.androidABI)")
    }
    public var isInstalled: Bool { isInstalled(for: .aosp) }
    public func isInstalled(for flavor: SystemImageFlavor, version: AndroidVersion = .android15) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath: installationReceipt(for: flavor, version: version).path)
            && fm.isExecutableFile(atPath: adb.path)
            && fm.isExecutableFile(atPath: emulator.path)
            && fm.fileExists(atPath: image(flavor: flavor, version: version).appendingPathComponent("system.img").path)
    }
    public var environment: [String: String] {
        var result = ProcessInfo.processInfo.environment
        result["ANDROID_HOME"] = sdk.path
        result["ANDROID_SDK_ROOT"] = sdk.path
        result["ANDROID_AVD_HOME"] = avds.path
        result["PATH"] = sdk.appendingPathComponent("platform-tools").path + ":/usr/bin:/bin:/usr/sbin:/sbin"
        // Do not inherit Studio's Qt plugin paths into our standalone emulator.
        result.removeValue(forKey: "QT_QPA_PLATFORM_PLUGIN_PATH")
        result.removeValue(forKey: "QT_PLUGIN_PATH")
        return result
    }
    public func prepareDirectories() throws {
        for directory in [root, sdk, avds, logs] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
    }
}

public enum EmulatorDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case embedded, nativeWindow
    public var id: String { rawValue }
    public var title: String { self == .embedded ? "Embedded in MandroidE" : "Android Emulator Window" }
}

public enum DisplayQuality: String, Codable, CaseIterable, Identifiable, Sendable {
    case efficient, balanced, sharp
    public var id: String { rawValue }
    public var title: String {
        switch self { case .efficient: "Efficient · 30 FPS"; case .balanced: "Balanced · 60 FPS"; case .sharp: "Sharp · 60 FPS" }
    }
    public var maxSize: Int { switch self { case .efficient: 1024; case .balanced: 1280; case .sharp: 1920 } }
    public var maxFPS: Int { self == .efficient ? 30 : 60 }
    public var bitRate: Int { switch self { case .efficient: 2_000_000; case .balanced: 4_000_000; case .sharp: 8_000_000 } }
    public var serverOptions: [String] { ["max_size=\(maxSize)", "max_fps=\(maxFPS)", "video_bit_rate=\(bitRate)"] }
}

public struct DeviceProfile: Identifiable, Codable, Equatable, Sendable {
    public var id: UUID
    public var name: String
    public var memoryMB: Int
    public var cpuCount: Int
    public var rootEnabled: Bool
    public var softwareGraphics: Bool
    public var writableSystem: Bool
    public var imageFlavor: SystemImageFlavor
    public var magiskEnabled: Bool
    public var androidVersion: AndroidVersion
    public var automaticRoot: Bool
    public var displayMode: EmulatorDisplayMode
    public var displayQuality: DisplayQuality
    public var disableSecureFlag: Bool
    public var hardware: DeviceHardware
    public var gameControls: GameControls
    public init(id: UUID = UUID(), name: String = "Android 15", memoryMB: Int = 2048,
                cpuCount: Int = 2, rootEnabled: Bool = false, softwareGraphics: Bool = false,
                writableSystem: Bool = false, imageFlavor: SystemImageFlavor = .googlePlay, magiskEnabled: Bool = false,
                androidVersion: AndroidVersion = .android15, automaticRoot: Bool = false,
                displayMode: EmulatorDisplayMode = .embedded, displayQuality: DisplayQuality = .balanced,
                disableSecureFlag: Bool = true, hardware: DeviceHardware = DeviceHardware(), gameControls: GameControls = GameControls()) {
        self.id = id; self.name = name; self.memoryMB = memoryMB
        self.cpuCount = cpuCount; self.rootEnabled = rootEnabled; self.softwareGraphics = softwareGraphics
        self.writableSystem = writableSystem
        self.imageFlavor = imageFlavor
        self.magiskEnabled = magiskEnabled
        self.androidVersion = androidVersion; self.automaticRoot = automaticRoot
        self.displayMode = displayMode; self.displayQuality = displayQuality; self.disableSecureFlag = disableSecureFlag
        self.hardware = hardware; self.gameControls = gameControls
    }
    private enum CodingKeys: String, CodingKey {
        case id, name, memoryMB, cpuCount, rootEnabled, softwareGraphics, writableSystem, imageFlavor, magiskEnabled, androidVersion, automaticRoot
        case displayMode, displayQuality, disableSecureFlag
        case hardware, gameControls
    }
    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        name = try values.decode(String.self, forKey: .name)
        memoryMB = try values.decode(Int.self, forKey: .memoryMB)
        cpuCount = try values.decode(Int.self, forKey: .cpuCount)
        rootEnabled = try values.decode(Bool.self, forKey: .rootEnabled)
        softwareGraphics = try values.decode(Bool.self, forKey: .softwareGraphics)
        writableSystem = try values.decodeIfPresent(Bool.self, forKey: .writableSystem) ?? false
        // Existing AOSP userdata must never be booted with a different system image.
        imageFlavor = try values.decodeIfPresent(SystemImageFlavor.self, forKey: .imageFlavor) ?? .aosp
        magiskEnabled = try values.decodeIfPresent(Bool.self, forKey: .magiskEnabled) ?? false
        androidVersion = try values.decodeIfPresent(AndroidVersion.self, forKey: .androidVersion) ?? .android15
        automaticRoot = try values.decodeIfPresent(Bool.self, forKey: .automaticRoot) ?? false
        displayMode = try values.decodeIfPresent(EmulatorDisplayMode.self, forKey: .displayMode) ?? .embedded
        displayQuality = try values.decodeIfPresent(DisplayQuality.self, forKey: .displayQuality) ?? .balanced
        disableSecureFlag = try values.decodeIfPresent(Bool.self, forKey: .disableSecureFlag) ?? true
        hardware = try values.decodeIfPresent(DeviceHardware.self, forKey: .hardware) ?? DeviceHardware()
        gameControls = try values.decodeIfPresent(GameControls.self, forKey: .gameControls) ?? GameControls()
    }
    public var avdName: String { "mandroide_" + id.uuidString.lowercased().replacingOccurrences(of: "-", with: "") }
    public func validated() throws -> Self {
        try hardware.validate(); try gameControls.validate()
        guard (1024...16384).contains(memoryMB), (1...16).contains(cpuCount),
              !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !name.contains(where: \.isNewline), name.count <= 80 else {
            throw MandroidError.message("Invalid device name or configuration.")
        }
        guard imageFlavor.supportsRoot || !rootEnabled else {
            throw MandroidError.message("Google Play images use Magisk su and do not support direct adb root.")
        }
        guard !writableSystem || imageFlavor.supportsRoot || magiskEnabled || automaticRoot else {
            throw MandroidError.message("Writable /system on Google Play requires Magisk or automatic root setup.")
        }
        guard !magiskEnabled || imageFlavor == .googlePlay else {
            throw MandroidError.message("Magisk mode is currently available for Google Play devices.")
        }
        return self
    }
}

public struct ProfileStore: Sendable {
    public let paths: RuntimePaths
    public init(paths: RuntimePaths) { self.paths = paths }
    public func load() throws -> [DeviceProfile] {
        guard FileManager.default.fileExists(atPath: paths.profiles.path) else { return [DeviceProfile()] }
        let profiles = try JSONDecoder().decode([DeviceProfile].self, from: Data(contentsOf: paths.profiles))
        guard Set(profiles.map(\.id)).count == profiles.count else {
            throw MandroidError.message("Invalid device library. Check devices.json in the data folder.")
        }
        return try profiles.map { try $0.validated() }
    }
    public func save(_ profiles: [DeviceProfile]) throws {
        try paths.prepareDirectories()
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(profiles).write(to: paths.profiles, options: .atomic)
    }
}

public enum AVDConfiguration {
    public static func write(_ profile: DeviceProfile, paths: RuntimePaths,
                             architecture: HostArchitecture = .current, stagingAVDs: URL? = nil) throws {
        let profile = try profile.validated()
        try paths.prepareDirectories()
        let avds = stagingAVDs ?? paths.avds
        let directory = avds.appendingPathComponent(profile.avdName + ".avd")
        if stagingAVDs == nil, DeviceStorage.hasUserData(profile: profile, paths: paths) {
            let oldConfig = (try? String(contentsOf: directory.appendingPathComponent("config.ini"), encoding: .utf8)) ?? ""
            let oldSize = oldConfig.split(whereSeparator: \.isNewline).first(where: { $0.hasPrefix("disk.dataPartition.size=") })
                .map { String($0.dropFirst("disk.dataPartition.size=".count)) } ?? "6G"
            guard DeviceStorage.partitionBytes(oldSize) == Int64(profile.hardware.dataDiskGB) * 1_073_741_824 else {
                throw MandroidError.message("Data capacity can only be changed before the first boot. Create a new device to choose a different capacity.")
            }
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let config = """
        AvdId=\(profile.avdName)
        avd.ini.displayname=\(profile.name)
        avd.ini.encoding=UTF-8
        abi.type=\(architecture.androidABI)
        hw.cpu.arch=\(architecture == .arm64 ? "arm64" : "x86_64")
        hw.cpu.ncore=\(profile.cpuCount)
        hw.ramSize=\(profile.memoryMB)
        hw.lcd.width=\(profile.hardware.width)
        hw.lcd.height=\(profile.hardware.height)
        hw.lcd.density=\(profile.hardware.density)
        hw.screen=multi-touch
        hw.keyboard=yes
        hw.mainKeys=no
        hw.gpu.enabled=yes
        hw.gpu.mode=\(profile.softwareGraphics ? "software" : "auto")
        hw.audioInput=\(profile.androidVersion.rawValue <= 32 ? "no" : "yes")
        hw.audioOutput=yes
        hw.camera.back=none
        hw.camera.front=none
        hw.sensors.orientation=yes
        hw.sensors.proximity=yes
        disk.dataPartition.size=\(profile.hardware.dataDiskGB)G
        image.sysdir.1=\(paths.image(flavor: profile.imageFlavor, architecture: architecture, version: profile.androidVersion).path)/
        tag.id=\(profile.imageFlavor.rawValue)
        tag.display=\(profile.imageFlavor.tagDisplay)
        target=android-\(profile.androidVersion.rawValue)
        skin.name=\(profile.hardware.width)x\(profile.hardware.height)
        showDeviceFrame=no
        fastboot.forceColdBoot=yes
        fastboot.forceFastBoot=no
        PlayStore.enabled=\(profile.imageFlavor == .googlePlay)
        """
        let finalDirectory = paths.avds.appendingPathComponent(profile.avdName + ".avd")
        let descriptor = "avd.ini.encoding=UTF-8\npath=\(finalDirectory.path)\ntarget=android-\(profile.androidVersion.rawValue)\n"
        try config.write(to: directory.appendingPathComponent("config.ini"), atomically: true, encoding: .utf8)
        try descriptor.write(to: avds.appendingPathComponent(profile.avdName + ".ini"), atomically: true, encoding: .utf8)
    }

    public static func launchArguments(_ profile: DeviceProfile, port: Int, headless: Bool = true,
                                       magiskRamdisk: URL? = nil, muteAudio: Bool = false) -> [String] {
        var args = ["-avd", profile.avdName, "-port", String(port), "-memory", String(profile.memoryMB),
                    "-cores", String(profile.cpuCount), "-gpu", profile.softwareGraphics ? "software" : "auto",
                    "-no-snapshot", "-no-boot-anim", "-no-skin", "-netdelay", "none", "-netspeed", "full"]
        if headless { args.append("-no-window") }
        // Older ARM images predate the current Vulkan renderer. Keep GLES available.
        if profile.androidVersion.rawValue <= 32 { args += ["-feature", "-Vulkan"] }
        if muteAudio { args.append("-no-audio") }
        // /system writes use a private OverlayFS backing image inside this AVD's
        // userdata. Never ask the emulator to copy/modify a shared system image.
        if profile.magiskEnabled, let magiskRamdisk { args += ["-ramdisk", magiskRamdisk.path] }
        return args
    }
}

public enum RootVerification {
    public static func matches(_ output: String, enabled: Bool) -> Bool {
        guard let uid = Int(output.trimmingCharacters(in: .whitespacesAndNewlines)) else { return false }
        return enabled ? uid == 0 : uid == 2000
    }
}
