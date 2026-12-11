import Foundation
import Testing
@testable import MandroidCore

@Suite("Crash recovery and exclusive data access")
struct RecoveryTests {
    private func paths() throws -> RuntimePaths {
        let paths = RuntimePaths(root: FileManager.default.temporaryDirectory.appendingPathComponent("MandroidE-recovery-\(UUID())"))
        try paths.prepareDirectories(); return paths
    }
    private func write(_ text: String, _ url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(text.utf8).write(to: url)
    }

    // Stop at every persistent filesystem boundary, then reconstruct from disk
    // with a new recovery instance, including after the metadata rename.
    @Test(arguments: 0...6)
    func interruptedRuntimeInstallRestoresToolsImageAndReceipt(stepCount: Int) throws {
        let paths = try paths(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let original = paths.sdk.appendingPathComponent("emulator/version")
        let image = paths.sdk.appendingPathComponent("system-images/new/system.img")
        let staged = paths.root.appendingPathComponent(".staging/test")
        try write("old tools", original); try write("old receipt", paths.installationReceipt)
        try write("new tools", staged.appendingPathComponent("emulator/version"))
        try write("new image", staged.appendingPathComponent("image/system.img"))
        let transaction = try FileTransaction(root: paths.root, changes: [
            .init(source: staged.appendingPathComponent("emulator"), destination: paths.sdk.appendingPathComponent("emulator")),
            .init(source: staged.appendingPathComponent("image"), destination: image.deletingLastPathComponent())
        ], metadata: Data("new receipt".utf8), metadataURL: paths.installationReceipt, label: "runtime test")
        for step in 0..<stepCount {
            if step.isMultiple(of: 2) { try transaction.stageOriginal(at: step / 2) }
            else { try transaction.installReplacement(at: step / 2) }
        }
        #expect(try RuntimeRecovery.recover(paths: paths).count == 1)
        #expect(try String(contentsOf: original, encoding: .utf8) == "old tools")
        #expect(try String(contentsOf: paths.installationReceipt, encoding: .utf8) == "old receipt")
        #expect(!FileTransaction.exists(image))
        #expect(try RuntimeRecovery.recover(paths: paths).isEmpty)
        #expect(!FileTransaction.exists(staged))
    }

    @Test(arguments: [false, true])
    func interruptedRemovalRestoresDeviceUntilCommit(committed: Bool) throws {
        let paths = try paths(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let profile = DeviceProfile(name: "Keep unless committed"), keep = DeviceProfile(name: "Keep always")
        try ProfileStore(paths: paths).save([profile, keep])
        let avd = paths.avds.appendingPathComponent(profile.avdName + ".avd")
        let keepData = paths.avds.appendingPathComponent(keep.avdName + ".avd/userdata.img")
        let patch = MagiskInstallation.directory(paths: paths, profile: profile)
        try write("account and apps", avd.appendingPathComponent("userdata.img"))
        try write("keep", keepData); try write("patch", patch.appendingPathComponent("ramdisk.img"))
        var transaction = try FileTransaction(root: paths.root, changes: [
            .init(source: nil, destination: avd), .init(source: nil, destination: patch)
        ], metadata: JSONEncoder().encode([keep]), metadataURL: paths.profiles, label: "delete test")
        for index in transaction.journal.entries.indices {
            try transaction.stageOriginal(at: index); try transaction.installReplacement(at: index)
        }
        if committed { try transaction.markCommitted() }
        _ = try RuntimeRecovery.recover(paths: paths)
        #expect(try ProfileStore(paths: paths).load() == (committed ? [keep] : [profile, keep]))
        #expect(FileTransaction.exists(avd) == !committed)
        #expect(FileTransaction.exists(patch) == !committed)
        #expect(try String(contentsOf: keepData, encoding: .utf8) == "keep")
    }

    @Test func recoveryCanItselfBeInterruptedWithoutDeletingRestoredFiles() throws {
        let paths = try paths(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let original = paths.sdk.appendingPathComponent("tool")
        let staged = paths.root.appendingPathComponent("stage/tool")
        try write("old", original); try write("new", staged); try write("old receipt", paths.installationReceipt)
        let transaction = try FileTransaction(root: paths.root, changes: [.init(source: staged, destination: original)],
                                              metadata: Data("new receipt".utf8), metadataURL: paths.installationReceipt, label: "retry rollback")
        for index in transaction.journal.entries.indices {
            try transaction.stageOriginal(at: index); try transaction.installReplacement(at: index)
        }
        try transaction.restoreOriginal(at: 1)
        _ = try RuntimeRecovery.recover(paths: paths)
        #expect(try String(contentsOf: original, encoding: .utf8) == "old")
        #expect(try String(contentsOf: paths.installationReceipt, encoding: .utf8) == "old receipt")
    }

    @Test func committedRuntimeKeepsNewDataAndOnlyDiscardsBackups() throws {
        let paths = try paths(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let original = paths.sdk.appendingPathComponent("tool"), staged = paths.root.appendingPathComponent("stage/tool")
        try write("old", original); try write("new", staged)
        var transaction = try FileTransaction(root: paths.root, changes: [.init(source: staged, destination: original)],
                                              metadata: Data("new receipt".utf8), metadataURL: paths.installationReceipt, label: "committed")
        for index in transaction.journal.entries.indices {
            try transaction.stageOriginal(at: index); try transaction.installReplacement(at: index)
        }
        try transaction.markCommitted()
        _ = try RuntimeRecovery.recover(paths: paths)
        #expect(try String(contentsOf: original, encoding: .utf8) == "new")
        #expect(try String(contentsOf: paths.installationReceipt, encoding: .utf8) == "new receipt")
        #expect(!FileTransaction.exists(transaction.directory))
    }

    @Test func corruptOrSymlinkedJournalsPreserveRecoveryData() throws {
        let paths = try paths(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let transaction = paths.root.appendingPathComponent(".transactions/\(UUID())")
        try write("broken json", transaction.appendingPathComponent("journal.json"))
        try write("precious", transaction.appendingPathComponent("originals/0"))
        #expect(throws: (any Error).self) { try RuntimeRecovery.recover(paths: paths) }
        #expect(try String(contentsOf: transaction.appendingPathComponent("originals/0"), encoding: .utf8) == "precious")
        try FileManager.default.removeItem(at: paths.root.appendingPathComponent(".transactions"))
        let outside = paths.root.appendingPathComponent("outside")
        try write("sentinel", outside.appendingPathComponent("sentinel"))
        try FileManager.default.createSymbolicLink(at: paths.root.appendingPathComponent(".transactions"), withDestinationURL: outside)
        #expect(throws: (any Error).self) { try RuntimeRecovery.recover(paths: paths) }
        #expect(FileTransaction.exists(outside.appendingPathComponent("sentinel")))
    }

    @Test func lockRejectsSecondOwnerAndReleasesOnClose() throws {
        let paths = try paths(); defer { try? FileManager.default.removeItem(at: paths.root) }
        var first: RuntimeDataLock? = try RuntimeDataLock(paths: paths)
        #expect(first != nil)
        #expect(throws: (any Error).self) { try RuntimeDataLock(paths: paths) }
        first = nil
        _ = try RuntimeDataLock(paths: paths)
    }

    @Test func failedRecoveryKeepsBackupAndCanResumeAfterIOProblemIsFixed() throws {
        let paths = try paths(); defer { try? FileManager.default.removeItem(at: paths.root) }
        let parent = paths.sdk.appendingPathComponent("nested"), destination = parent.appendingPathComponent("tool")
        let source = paths.root.appendingPathComponent("stage/tool")
        try write("old", destination); try write("new", source)
        let transaction = try FileTransaction(root: paths.root, changes: [.init(source: source, destination: destination)],
                                              metadata: Data("receipt".utf8), metadataURL: paths.installationReceipt, label: "I/O failure")
        try transaction.stageOriginal(at: 0); try transaction.installReplacement(at: 0)
        try FileManager.default.removeItem(at: parent)
        try write("blocks directory creation", parent)
        #expect(throws: RuntimeRecoveryError.self) { try RuntimeRecovery.recover(paths: paths) }
        #expect(try String(contentsOf: transaction.directory.appendingPathComponent("originals/0"), encoding: .utf8) == "old")
        try FileManager.default.removeItem(at: parent)
        _ = try RuntimeRecovery.recover(paths: paths)
        #expect(try String(contentsOf: destination, encoding: .utf8) == "old")
    }
}
