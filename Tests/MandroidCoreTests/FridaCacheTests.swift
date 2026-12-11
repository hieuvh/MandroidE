import Foundation
import Testing
@testable import MandroidCore

@Suite("Pinned Frida offline cache")
struct FridaCacheTests {
    private func root() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("Frida-cache-\(UUID())")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func cache(_ root: URL, mutation: String? = nil) throws -> URL {
        let directory = root.appendingPathComponent("tools/frida/16.7.19/arm64-v8a")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let binary = directory.appendingPathComponent("frida-server")
        var elf = Data(repeating: 0, count: 64)
        elf.replaceSubrange(0..<6, with: [0x7f, 0x45, 0x4c, 0x46, 2, 1])
        elf[18] = mutation == "elf" ? 62 : 183
        try elf.write(to: binary)
        var receipt = ["version": "16.7.19", "abi": "arm64-v8a", "binarySHA256": MagiskInstallation.digest(binary)]
        switch mutation {
        case "hash": try Data(repeating: 1, count: 64).write(to: binary)
        case "version": receipt["version"] = "17.31.1"
        case "abi": receipt["abi"] = "x86_64"
        case "digest": receipt["binarySHA256"] = "short"
        case "archive": receipt["archiveSHA256"] = "invalid"
        default: break
        }
        try JSONSerialization.data(withJSONObject: receipt).write(to: directory.appendingPathComponent("receipt.json"))
        return binary
    }

    @Test func exactPinReusesOnlyAnIntactMatchingCache() throws {
        let root = try root(); defer { try? FileManager.default.removeItem(at: root) }
        let binary = try cache(root)
        #expect(try FridaArtifact.verifiedCachedBinary(version: "16.7.19", architecture: .arm64, paths: RuntimePaths(root: root)) == binary)
        #expect(try FridaArtifact.verifiedCachedBinary(version: "17.31.1", architecture: .arm64, paths: RuntimePaths(root: root)) == nil)
    }

    @Test(arguments: ["hash", "version", "abi", "elf", "digest", "archive"])
    func rejectsCorruptOrMismatchedCache(mutation: String) throws {
        let root = try root(); defer { try? FileManager.default.removeItem(at: root) }
        _ = try cache(root, mutation: mutation)
        #expect(try FridaArtifact.verifiedCachedBinary(version: "16.7.19", architecture: .arm64, paths: RuntimePaths(root: root)) == nil)
    }

    @Test func missingCacheDoesNotWriteAndUnsafePinsAreRejected() throws {
        let root = try root(); defer { try? FileManager.default.removeItem(at: root) }
        let paths = RuntimePaths(root: root)
        #expect(try FridaArtifact.verifiedCachedBinary(version: "16.7.19", architecture: .arm64, paths: paths) == nil)
        #expect(throws: (any Error).self) { try FridaArtifact.verifiedCachedBinary(version: "../16", paths: paths) }
        #expect(try FileManager.default.contentsOfDirectory(atPath: root.path).isEmpty)
    }
}
