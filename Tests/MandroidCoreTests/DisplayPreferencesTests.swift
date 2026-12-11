import Foundation
import Testing
@testable import MandroidCore

@Suite("Display modes, capture policy and decoder backpressure")
struct DisplayPreferencesTests {
    @Test func migratesExistingDevicesAndPersistsExplicitPreferences() throws {
        let old = Data(#"{"id":"11111111-2222-4333-8444-555555555555","name":"Existing","memoryMB":4096,"cpuCount":4,"rootEnabled":false,"softwareGraphics":false,"imageFlavor":"google_apis_playstore","androidVersion":31,"magiskEnabled":true}"#.utf8)
        var profile = try JSONDecoder().decode(DeviceProfile.self, from: old)
        #expect(profile.disableSecureFlag)
        #expect(profile.displayMode == .embedded)
        #expect(profile.displayQuality == .balanced)
        #expect(profile.magiskEnabled && profile.androidVersion == .android12)
        profile.disableSecureFlag = false; profile.displayMode = .nativeWindow; profile.displayQuality = .sharp
        #expect(try JSONDecoder().decode(DeviceProfile.self, from: JSONEncoder().encode(profile)) == profile)
        let native = AVDConfiguration.launchArguments(profile, port: 5580, headless: profile.displayMode == .embedded)
        #expect(!native.contains("-no-window"))
        #expect(native.contains("-no-snapshot"))
    }
    @Test func resumesOnlyAtKeyFramesAfterRendererBackpressure() {
        func frame(_ key: Bool, config: Bool = false) -> EncodedVideoPacket {
            EncodedVideoPacket(data: Data([1]), timestamp: 0, isConfiguration: config, isKeyFrame: key)
        }
        var gate = VideoFrameGate()
        let results = [
            gate.accepts(frame(false, config: true), rendererReady: false),
            gate.accepts(frame(false), rendererReady: true),
            gate.accepts(frame(true), rendererReady: true),
            gate.accepts(frame(false), rendererReady: true),
            gate.accepts(frame(false), rendererReady: false),
            gate.accepts(frame(false), rendererReady: true),
            gate.accepts(frame(true), rendererReady: true)
        ]
        #expect(results == [true, false, true, true, false, false, true])
    }
    @Test func presetsReduceTrafficAndLeaveSharpOptionAvailable() {
        #expect(DisplayQuality.balanced.maxSize == 1280)
        #expect(DisplayQuality.balanced.bitRate < DisplayQuality.sharp.bitRate)
        #expect(DisplayQuality.efficient.maxFPS == 30)
        #expect(DisplayQuality.sharp.serverOptions.contains("max_size=1920"))
    }
    @Test func onlyAcceptsValidAndroidRotationPolicies() {
        #expect(UserRotation.lockedValue("lock 0\n") == 0)
        #expect(UserRotation.lockedValue("lock 3") == 3)
        #expect(UserRotation.lockedValue("free") == nil)
        #expect(UserRotation.lockedValue("lock 4") == nil)
        #expect(UserRotation.lockedValue("lock 1; reboot") == nil)
    }
    @Test @MainActor func stoppedSessionNeverDownloadsOrReportsAnActiveOverride() async throws {
        let paths = RuntimePaths(root: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString))
        let policy = ScreenCapturePolicy(paths: paths)
        try await policy.start(emulator: EmulatorSession(paths: paths))
        #expect(!policy.isActive)
        #expect(!FileManager.default.fileExists(atPath: paths.root.path))
    }
}
