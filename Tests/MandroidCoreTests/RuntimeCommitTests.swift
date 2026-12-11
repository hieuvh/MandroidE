import Foundation
import Testing
@testable import MandroidCore

@Suite("Adding Google Play without losing AOSP data")
struct RuntimeCommitTests {
    private func write(_ text: String, to file: URL) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: file)
    }

    @Test func installingPlayPreservesAOSPAndAVDData() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = RuntimePaths(root: root)
        let staged = root.appendingPathComponent("stage")
        let playRelative = "system-images/android-35/google_apis_playstore/arm64-v8a"
        let aosp = paths.image(flavor: .aosp, architecture: .arm64).appendingPathComponent("system.img")
        let userData = paths.avds.appendingPathComponent("old-device.avd/userdata-qemu.img")
        try write("AOSP", to: aosp)
        try write("USER DATA", to: userData)
        try write("OLD TOOLS", to: paths.sdk.appendingPathComponent("emulator/version"))
        try write("NEW TOOLS", to: staged.appendingPathComponent("emulator/version"))
        try write("GOOGLE PLAY", to: staged.appendingPathComponent(playRelative + "/system.img"))
        try RuntimeCommitter.commit(stagedSDK: staged, sdk: paths.sdk, components: ["emulator", playRelative],
                                    receipt: Data("receipt".utf8), receiptURL: paths.installationReceipt(for: .googlePlay),
                                    dataRoot: root)
        #expect(try String(contentsOf: aosp, encoding: .utf8) == "AOSP")
        #expect(try String(contentsOf: userData, encoding: .utf8) == "USER DATA")
        #expect(try String(contentsOf: paths.sdk.appendingPathComponent("emulator/version"), encoding: .utf8) == "NEW TOOLS")
        #expect(try String(contentsOf: paths.sdk.appendingPathComponent(playRelative + "/system.img"), encoding: .utf8) == "GOOGLE PLAY")
    }
    @Test(arguments: [false, true])
    func restoresExistingRuntimeWhenCommitFails(receiptFailure: Bool) throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let paths = RuntimePaths(root: root)
        let staged = root.appendingPathComponent("stage")
        try write("OLD TOOLS", to: paths.sdk.appendingPathComponent("emulator/version"))
        try write("NEW TOOLS", to: staged.appendingPathComponent("emulator/version"))
        let receiptURL = paths.installationReceipt(for: .googlePlay)
        if receiptFailure { try FileManager.default.createDirectory(at: receiptURL, withIntermediateDirectories: true) }
        #expect(throws: (any Error).self) {
            try RuntimeCommitter.commit(stagedSDK: staged, sdk: paths.sdk,
                                        components: receiptFailure ? ["emulator"] : ["emulator", "missing-component"],
                                        receipt: Data(), receiptURL: receiptURL, dataRoot: root)
        }
        #expect(try String(contentsOf: paths.sdk.appendingPathComponent("emulator/version"), encoding: .utf8) == "OLD TOOLS")
    }
}
