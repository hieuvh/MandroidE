import Foundation
import Testing
@testable import MandroidCore

@Suite("Android launcher activity resolution") @MainActor
struct PackageLauncherTests {
    @Test func opensResolvedLauncherWithoutDefaultCategoryRequirement() async throws {
        var commands: [[String]] = []
        try await AndroidPackageLauncher.open("com.topjohnwu.magisk") { arguments in
            commands.append(arguments)
            if arguments.contains("resolve-activity") {
                return "priority=0 match=0x108000 isDefault=false\ncom.topjohnwu.magisk/.ui.MainActivity\n"
            }
            return "Starting: Intent { cmp=com.topjohnwu.magisk/.ui.MainActivity }"
        }
        #expect(commands.count == 2)
        #expect(commands.last == ["shell", "am", "start", "-n", "com.topjohnwu.magisk/.ui.MainActivity"])
    }
    @Test func waitsForNewlyInstalledLauncherAndStopsAtTheBound() async throws {
        var count = 0
        try await AndroidPackageLauncher.open("com.topjohnwu.magisk", attempts: 3, retryDelay: .zero) { arguments in
            if arguments.contains("resolve-activity") {
                count += 1
                return count < 3 ? "No activity found" : "com.topjohnwu.magisk/a.b"
            }
            return "Starting"
        }
        #expect(count == 3)
        await #expect(throws: (any Error).self) {
            try await AndroidPackageLauncher.open("com.topjohnwu.magisk", attempts: 2, retryDelay: .zero) { _ in "No activity found" }
        }
    }
    @Test func rejectsOtherPackagesOrInjectedComponents() {
        #expect(AndroidPackageLauncher.component(in: "com.other/.Activity", package: "com.topjohnwu.magisk") == nil)
        #expect(AndroidPackageLauncher.component(in: "com.topjohnwu.magisk/.Main;touch /tmp/x", package: "com.topjohnwu.magisk") == nil)
    }
    @Test func failedActivityLaunchDoesNotReportSuccess() async {
        await #expect(throws: (any Error).self) {
            try await AndroidPackageLauncher.open("com.topjohnwu.magisk") { arguments in
                arguments.contains("resolve-activity") ? "com.topjohnwu.magisk/.ui.MainActivity" : "Error: Activity not started"
            }
        }
    }
}
