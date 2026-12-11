import Foundation

public struct DeviceRemoval: Sendable {
    public let paths: RuntimePaths
    public init(paths: RuntimePaths) { self.paths = paths }

    // Call only after stopping the owned emulator, display and Frida sessions.
    // Stage every device-owned path before committing the profile list.
    public func remove(id: UUID, activeDeviceID: UUID? = nil) throws -> [DeviceProfile] {
        guard activeDeviceID != id else { throw MandroidError.message("Stop the device before deleting its data.") }
        let store = ProfileStore(paths: paths), profiles = try store.load()
        guard let profile = profiles.first(where: { $0.id == id }) else { throw MandroidError.message("The device is no longer in the library.") }
        let fm = FileManager.default
        let root = paths.root.resolvingSymlinksInPath().standardizedFileURL.path + "/"
        var targets = [paths.avds.appendingPathComponent(profile.avdName + ".avd"),
                       paths.avds.appendingPathComponent(profile.avdName + ".ini"),
                       MagiskInstallation.directory(paths: paths, profile: profile),
                       paths.root.appendingPathComponent("frida/\(id.uuidString.lowercased())")]
        if fm.fileExists(atPath: paths.logs.path) {
            targets += try fm.contentsOfDirectory(at: paths.logs, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix(profile.avdName + "-") }
                .map { paths.logs.appendingPathComponent($0.lastPathComponent) }
        }
        for target in targets {
            guard target.deletingLastPathComponent().resolvingSymlinksInPath().standardizedFileURL.path.hasPrefix(root) else {
                throw MandroidError.message("Refusing to delete data outside the MandroidE folder.")
            }
        }
        let remaining = profiles.filter { $0.id != id }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let changes = targets.filter { FileTransaction.exists($0) }.map { FileTransaction.Change(source: nil, destination: $0) }
        var transaction = try FileTransaction(root: paths.root, changes: changes, metadata: encoder.encode(remaining),
                                              metadataURL: paths.profiles, label: "Delete device \(profile.name)")
        try transaction.commit()
        return remaining
    }
}
