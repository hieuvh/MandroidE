import Foundation
import Testing
@testable import MandroidCore

@Suite("SDK ZIP extraction")
struct RuntimeArchiveExtractionTests {
    @Test func extractsStreamingZIP64AndPreservesExecutablePermissions() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try #require(Bundle.module.url(forResource: "runtime-streaming-zip64", withExtension: "zip", subdirectory: "Fixtures"))
        try await RuntimeInstaller.extractArchive(archive, to: root)
        #expect(try String(contentsOf: root.appendingPathComponent("arm64-v8a/system.img"), encoding: .utf8) == "regression streaming zip64 payload")
        #expect(FileManager.default.isExecutableFile(atPath: root.appendingPathComponent("emulator/emulator").path))
    }

    @Test func rejectsTraversalBeforeCreatingExtractionDirectory() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let archive = try #require(Bundle.module.url(forResource: "runtime-traversal", withExtension: "zip", subdirectory: "Fixtures"))
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        let destination = root.appendingPathComponent("unpacked")
        do { try await RuntimeInstaller.extractArchive(archive, to: destination); Issue.record("Unsafe archive must be rejected") }
        catch { #expect(error.localizedDescription.contains("đường dẫn")) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }
}
