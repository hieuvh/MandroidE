import Foundation
import Testing
@testable import MandroidCore

@Suite("Writable system lifecycle")
struct WritableSystemTests {
    @Test func validatesAllVersionsWithoutChangingADBRootRules() throws {
        for version in AndroidVersion.allCases {
            for flavor in SystemImageFlavor.allCases {
                let profile = DeviceProfile(rootEnabled: flavor == .aosp, writableSystem: true,
                                            imageFlavor: flavor, magiskEnabled: flavor == .googlePlay,
                                            androidVersion: version)
                #expect(try profile.validated() == profile)
                #expect(!AVDConfiguration.launchArguments(profile, port: 5580).contains("-writable-system"))
            }
        }
        #expect(throws: (any Error).self) { try DeviceProfile(rootEnabled: true, writableSystem: true, magiskEnabled: true).validated() }
    }

    @Test func activationIsIdempotentAndPreservesExistingBacking() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        let first = SystemWritePlan(), second = SystemWritePlan()
        let output = try await fixture.run(first)
        #expect(output.contains("MANDROID_SYSTEM_OVERLAY_READY"))
        #expect(try String(contentsOf: fixture.probe(first), encoding: .utf8) == first.token)
        try FileManager.default.removeItem(at: fixture.probe(first))
        try "persisted-user-changes".write(to: fixture.image, atomically: true, encoding: .utf8)
        _ = try await fixture.run(second)
        #expect(try String(contentsOf: fixture.image, encoding: .utf8) == "persisted-user-changes")
        #expect(try fixture.calls().filter { $0 == "format" }.count == 1)
        #expect(try fixture.calls().filter { $0.hasPrefix("mount") }.count == 2)
    }

    @Test func rejectsUnownedDirectoriesWithoutFormatting() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        try FileManager.default.createDirectory(at: fixture.base, withIntermediateDirectories: true)
        try "valuable".write(to: fixture.image, atomically: true, encoding: .utf8)
        do { _ = try await fixture.run(SystemWritePlan()); Issue.record("Must reject unowned backing") }
        catch { #expect(error.localizedDescription.contains("not owned by MandroidE")) }
        #expect(try String(contentsOf: fixture.image, encoding: .utf8) == "valuable")
        #expect(try fixture.calls().isEmpty)
    }

    @Test func rejectsBackingSymlinksWithoutTouchingTheirTarget() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        try fixture.ownedDirectory()
        let target = fixture.root.appendingPathComponent("valuable-image")
        try "valuable".write(to: target, atomically: true, encoding: .utf8)
        try FileManager.default.createSymbolicLink(at: fixture.image, withDestinationURL: target)
        do { _ = try await fixture.run(SystemWritePlan()); Issue.record("Must reject symlink") }
        catch { #expect(error.localizedDescription.contains("symlink")) }
        #expect(try String(contentsOf: target, encoding: .utf8) == "valuable")
        #expect(try fixture.calls().isEmpty)
    }

    @Test func refusesOtherOverlaysWithoutDeletingExistingProbe() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        let plan = SystemWritePlan()
        try "user-owned".write(to: fixture.probe(plan), atomically: true, encoding: .utf8)
        try "another-overlay \(fixture.system.path) overlay rw 0 0\n".write(to: fixture.mounts, atomically: true, encoding: .utf8)
        do { _ = try await fixture.run(plan); Issue.record("Must reject another overlay") }
        catch { #expect(error.localizedDescription.contains("another overlay")) }
        #expect(try String(contentsOf: fixture.probe(plan), encoding: .utf8) == "user-owned")
        #expect(try !fixture.calls().contains(where: { $0.hasPrefix("mount") }))
    }

    @Test func failedMountUnwindsOnlyItsOwnMountAndCanRetry() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        do { _ = try await fixture.run(SystemWritePlan(), failOverlay: true); Issue.record("Expected failed mount") }
        catch { #expect(error.localizedDescription.contains("mock overlay failure")) }
        #expect(try fixture.calls().contains("unmount"))
        #expect(try String(contentsOf: fixture.mounts, encoding: .utf8).isEmpty)
        #expect(FileManager.default.fileExists(atPath: fixture.image.path))
        _ = try await fixture.run(SystemWritePlan())
        #expect(try fixture.calls().filter { $0 == "format" }.count == 1)
    }

    @Test func failedFormatDoesNotPublishOrDeleteUnrelatedFiles() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        let unrelated = fixture.root.appendingPathComponent("unrelated")
        try "keep".write(to: unrelated, atomically: true, encoding: .utf8)
        do { _ = try await fixture.run(SystemWritePlan(), failFormat: true); Issue.record("Expected failed format") }
        catch { #expect(error.localizedDescription.contains("mock format failure")) }
        #expect(!FileManager.default.fileExists(atPath: fixture.image.path))
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.base.path) == ["owner"])
        #expect(try String(contentsOf: unrelated, encoding: .utf8) == "keep")
    }
    @Test(arguments: [1, 100]) func waitsForDelayedLoopNodeWithBoundedRetries(failures: Int) async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        let plan = SystemWritePlan()
        if failures == 1 {
            #expect(try await fixture.run(plan, loopFailures: failures).contains("MANDROID_SYSTEM_OVERLAY_READY"))
            #expect(try fixture.calls().filter { $0 == "mount ext4" }.count == 2)
        } else {
            do { _ = try await fixture.run(plan, loopFailures: failures); Issue.record("Missing loop node must stop retrying") }
            catch { #expect(error.localizedDescription.contains("No such file or directory")) }
            #expect(try fixture.calls().filter { $0 == "mount ext4" }.count == 10)
            #expect(try String(contentsOf: fixture.mounts, encoding: .utf8).isEmpty)
        }
        #expect(try fixture.calls().filter { $0 == "format" }.count == 1)
        #expect(FileManager.default.fileExists(atPath: fixture.image.path))
    }
    @Test func permanentBackingMountFailureIsNotRetried() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        do { _ = try await fixture.run(SystemWritePlan(), failBackingMount: true); Issue.record("Permission failure must propagate") }
        catch { #expect(error.localizedDescription.contains("Permission denied")) }
        #expect(try fixture.calls().filter { $0 == "mount ext4" }.count == 1)
        #expect(FileManager.default.fileExists(atPath: fixture.image.path))
    }
    @Test func probeCleanupDeletesOnlyItsOwnToken() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        let plan = SystemWritePlan(), probe = fixture.probe(plan)
        let command = plan.cleanupProbe.replacingOccurrences(of: plan.probe, with: probe.path)
        try "unrelated".write(to: probe, atomically: true, encoding: .utf8)
        _ = try await CommandRunner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", command])
        #expect(try String(contentsOf: probe, encoding: .utf8) == "unrelated")
        try plan.token.write(to: probe, atomically: true, encoding: .utf8)
        _ = try await CommandRunner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", command])
        #expect(!FileManager.default.fileExists(atPath: probe.path))
    }
    @Test func bootInstallerIsIdempotentAndNeverMountsLate() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        let plan = SystemWriteBootPlan()
        #expect(try await fixture.runScript(plan.installScript).contains("MANDROID_BOOT_INSTALLED"))
        #expect(try await fixture.runScript(plan.installScript).contains("MANDROID_BOOT_UNCHANGED"))
        #expect(try fixture.calls().isEmpty)
        #expect(!FileManager.default.fileExists(atPath: fixture.image.path))
    }
    @Test func bootHookHonorsDisabledFlag() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        try fixture.ownedDirectory()
        try "0".write(to: fixture.base.appendingPathComponent("enabled"), atomically: true, encoding: .utf8)
        _ = try await fixture.runScript(SystemWriteBootPlan().bootScript)
        #expect(!FileManager.default.fileExists(atPath: fixture.image.path))
        #expect(try fixture.calls().isEmpty)
    }
    @Test func bootHookMountsAndRecordsThisBootWithoutLeavingProbe() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        let plan = SystemWriteBootPlan()
        _ = try await fixture.runScript(plan.installScript)
        _ = try await fixture.runScript(plan.bootScript)
        #expect(try String(contentsOf: fixture.base.appendingPathComponent("early-boot-id"), encoding: .utf8) == "fixture-boot-id\n")
        #expect(try String(contentsOf: fixture.base.appendingPathComponent("boot.log"), encoding: .utf8).contains("MANDROID_EARLY_SYSTEM_READY"))
        #expect(try FileManager.default.contentsOfDirectory(atPath: fixture.system.path).isEmpty)
        #expect(try fixture.calls().filter { $0 == "format" }.count == 1)
    }
    @Test func bootInstallerPreservesUnownedScript() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        let directory = fixture.root.appendingPathComponent("data/post-fs-data.d")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let script = directory.appendingPathComponent("mandroide-system-rw.sh")
        try "unrelated".write(to: script, atomically: true, encoding: .utf8)
        do { _ = try await fixture.runScript(SystemWriteBootPlan().installScript); Issue.record("Unowned script must be preserved") }
        catch { #expect(error.localizedDescription.contains("another boot script")) }
        #expect(try String(contentsOf: script, encoding: .utf8) == "unrelated")
    }
    @Test func disablingBootFlagDoesNotDeleteBacking() async throws {
        let fixture = try ShellFixture(); defer { fixture.remove() }
        let plan = SystemWriteBootPlan()
        _ = try await fixture.runScript(plan.installScript)
        try "user-data".write(to: fixture.image, atomically: true, encoding: .utf8)
        _ = try await fixture.runScript(plan.disableScript)
        #expect(try String(contentsOf: fixture.base.appendingPathComponent("enabled"), encoding: .utf8) == "0")
        #expect(try String(contentsOf: fixture.image, encoding: .utf8) == "user-data")
        _ = try await fixture.runScript(plan.bootScript)
        #expect(try fixture.calls().isEmpty)
    }
}

/// Execute the generated shell's control flow using ordinary temporary files.
/// Only mount/mkfs/label/ownership commands are simulated; this never mounts a
/// host filesystem, invokes a real formatter, or writes outside this directory.
private struct ShellFixture {
    let root: URL
    var base: URL { root.appendingPathComponent("data/backing") }
    var image: URL { base.appendingPathComponent("overlay-v1.img") }
    var backing: URL { root.appendingPathComponent("backing-mount") }
    var system: URL { root.appendingPathComponent("system") }
    var mounts: URL { root.appendingPathComponent("mounts") }
    var bin: URL { root.appendingPathComponent("bin") }
    init() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent("rw-overlay-tests-" + UUID().uuidString)
        for directory in [root, bin, system, root.appendingPathComponent("data"), root.appendingPathComponent("sys/loop99/loop")] {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        }
        try Data().write(to: mounts)
        try "nodev\toverlay\n".write(to: root.appendingPathComponent("filesystems"), atomically: true, encoding: .utf8)
        try "01234567-89ab-4cde-8f01-23456789abcd\n".write(to: root.appendingPathComponent("uuid"), atomically: true, encoding: .utf8)
        try "fixture-boot-id\n".write(to: root.appendingPathComponent("boot-id"), atomically: true, encoding: .utf8)
        let command = """
        #!/bin/sh
        set -eu
        case "${0##*/}" in
          id) echo 0 ;;
          truncate|chcon|chown|sync) : ;;
          getprop) echo "$BOOT_ENABLED" ;;
          mke2fs)
            echo format >> "$FIXTURE/calls"
            if [ "$FORMAT_FAIL" = 1 ]; then echo 'mock format failure' >&2; exit 1; fi
            for argument; do image="$argument"; done
            printf fake-ext4 > "$image" ;;
          mount)
            echo "mount $2" >> "$FIXTURE/calls"
            if [ "$2" = ext4 ]; then
              attempt=$(cat "$FIXTURE/loop-attempts" 2>/dev/null || echo 0)
              attempt=$((attempt + 1)); echo "$attempt" > "$FIXTURE/loop-attempts"
              if [ "$attempt" -le "$LOOP_FAILURES" ]; then echo 'losetup: /dev/block/loop99: No such file or directory' >&2; exit 1; fi
              if [ "$BACKING_FAIL" = 1 ]; then echo 'mount: Permission denied' >&2; exit 1; fi
              printf '%s' "$5" > "$FIXTURE/sys/loop99/loop/backing_file"
              echo "/dev/block/loop99 $6 ext4 rw 0 0" >> "$FIXTURE/mounts"
            else
              if [ "$OVERLAY_FAIL" = 1 ]; then echo 'mock overlay failure' >&2; exit 1; fi
              echo "$3 $6 overlay rw,$5 0 0" >> "$FIXTURE/mounts"
            fi ;;
          umount)
            echo unmount >> "$FIXTURE/calls"
            sed "\\| $1 |d" "$FIXTURE/mounts" > "$FIXTURE/mounts.next"
            mv "$FIXTURE/mounts.next" "$FIXTURE/mounts" ;;
        esac
        """
        for name in ["id", "truncate", "chcon", "chown", "mke2fs", "mount", "umount", "getprop", "sync"] {
            let file = bin.appendingPathComponent(name)
            try command.write(to: file, atomically: true, encoding: .utf8)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        }
    }
    func ownedDirectory() throws {
        try FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        try "MandroidE-system-rw-v1".write(to: base.appendingPathComponent("owner"), atomically: true, encoding: .utf8)
    }
    func probe(_ plan: SystemWritePlan) -> URL { system.appendingPathComponent(URL(fileURLWithPath: plan.probe).lastPathComponent) }
    func calls() throws -> [String] {
        let file = root.appendingPathComponent("calls")
        guard FileManager.default.fileExists(atPath: file.path) else { return [] }
        return try String(contentsOf: file, encoding: .utf8).split(whereSeparator: \.isNewline).map(String.init)
    }
    func run(_ plan: SystemWritePlan, failOverlay: Bool = false, failFormat: Bool = false,
             loopFailures: Int = 0, failBackingMount: Bool = false) async throws -> String {
        try await runScript(plan.setupScript, failOverlay: failOverlay, failFormat: failFormat,
                            loopFailures: loopFailures, failBackingMount: failBackingMount)
    }
    func runScript(_ input: String, failOverlay: Bool = false, failFormat: Bool = false, bootEnabled: Bool = false,
                   loopFailures: Int = 0, failBackingMount: Bool = false) async throws -> String {
        let script = input
            .replacingOccurrences(of: SystemWritePlan.directory, with: base.path)
            .replacingOccurrences(of: SystemWritePlan.backing, with: backing.path)
            .replacingOccurrences(of: "/data/adb", with: root.appendingPathComponent("data").path)
            .replacingOccurrences(of: "/system/bin/sh", with: "/bin/sh")
            .replacingOccurrences(of: "/system", with: system.path)
            .replacingOccurrences(of: "/proc/sys/kernel/random/uuid", with: root.appendingPathComponent("uuid").path)
            .replacingOccurrences(of: "/proc/sys/kernel/random/boot_id", with: root.appendingPathComponent("boot-id").path)
            .replacingOccurrences(of: "/proc/filesystems", with: root.appendingPathComponent("filesystems").path)
            .replacingOccurrences(of: "/proc/mounts", with: mounts.path)
            .replacingOccurrences(of: "/sys/class/block/", with: root.appendingPathComponent("sys").path + "/")
        return try await CommandRunner.run(URL(fileURLWithPath: "/bin/sh"), ["-c", script], environment: [
            "PATH": bin.path + ":/usr/bin:/bin", "FIXTURE": root.path,
            "OVERLAY_FAIL": failOverlay ? "1" : "0", "FORMAT_FAIL": failFormat ? "1" : "0"
            , "BOOT_ENABLED": bootEnabled ? "1" : "0", "LOOP_FAILURES": String(loopFailures), "BACKING_FAIL": failBackingMount ? "1" : "0"
        ], timeout: 5).output
    }
    func remove() { try? FileManager.default.removeItem(at: root) }
}
