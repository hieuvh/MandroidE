import Foundation
import Testing
@testable import MandroidCore

@Suite("Frida API 32 Zygisk compatibility")
struct FridaAPI32CompatibilityTests {
    @Test func absenceOfASettingIsNotDisabledOnEmulators() throws {
        #expect(try FridaAPI32Compatibility.setting(from: "\n") == .emulatorDefault)
        #expect(try FridaAPI32Compatibility.setting(from: "value=1\n") == .enabled)
        #expect(try FridaAPI32Compatibility.setting(from: "value=0\n") == .disabled)
    }

    @Test(arguments: ["error: locked", "value=2", "value=0\nvalue=1", "key=zygisk|value=0"])
    func unexpectedDatabaseRepliesAreRejected(reply: String) {
        #expect(throws: (any Error).self) { try FridaAPI32Compatibility.setting(from: reply) }
    }

    @Test func scopeIsOnlyMagiskPlayAPI32() {
        #expect(FridaAPI32Compatibility.applies(flavor: .googlePlay, version: .android12L, magisk: true))
        #expect(!FridaAPI32Compatibility.applies(flavor: .aosp, version: .android12L, magisk: true))
        #expect(!FridaAPI32Compatibility.applies(flavor: .googlePlay, version: .android12, magisk: true))
        #expect(!FridaAPI32Compatibility.applies(flavor: .googlePlay, version: .android13, magisk: true))
        #expect(!FridaAPI32Compatibility.applies(flavor: .googlePlay, version: .android12L, magisk: false))
        #expect(!FridaAPI32Compatibility.applies(flavor: .googlePlay, version: .android12L, magisk: true, architecture: .intel))
    }

    @Test func disablingPreservesOtherSettingsAndRootGrants() async throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Frida compat \(UUID())")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let database = directory.appendingPathComponent("magisk.db")
        let sqlite = URL(fileURLWithPath: "/usr/bin/sqlite3")
        _ = try await CommandRunner.run(sqlite, [database.path,
            "CREATE TABLE settings(key TEXT PRIMARY KEY,value INT); CREATE TABLE policies(uid INT PRIMARY KEY,policy INT); INSERT INTO settings VALUES('custom',42); INSERT INTO policies VALUES(2000,2);"])
        let binary = directory.appendingPathComponent("magisk binary")
        let script = "#!/bin/sh\n[ \"$1\" = --sqlite ] || exit 1\n/usr/bin/sqlite3 -list "
            + ShellQuoting.quote(database.path) + " \"$2\" | /usr/bin/sed 's/^/value=/'\n"
        try script.write(to: binary, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: binary.path)
        for _ in 0..<2 {
            let result = try await CommandRunner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", FridaAPI32Compatibility.disable(binary: binary.path)])
            #expect(try FridaAPI32Compatibility.setting(from: result.output) == .disabled)
        }
        let result = try await CommandRunner.run(sqlite, [database.path,
            "SELECT key,value FROM settings ORDER BY key; SELECT uid,policy FROM policies;"])
        #expect(result.output.trimmingCharacters(in: .whitespacesAndNewlines) == "custom|42\nzygisk|0\n2000|2")
    }
}
