import Foundation
import MandroidCore

extension MandroidEProbe {
    /// Installs only into an explicitly marked test library, using already accepted terms.
    @MainActor static func regressionRuntimes(root: URL, metadata: URL, versions: [AndroidVersion] = [.android12L, .android13, .android14], flavors: [SystemImageFlavor] = [.aosp, .googlePlay]) async throws {
        guard try String(contentsOf: root.appendingPathComponent(".regression-root"), encoding: .utf8)
            .trimmingCharacters(in: .whitespacesAndNewlines) == "disposable" else {
            throw MandroidError.message("Disposable runtime root required")
        }
        let paths = RuntimePaths(root: root)
        let lock = try RuntimeDataLock(paths: paths)
        defer { withExtendedLifetime(lock) {} }
        guard try ProfileStore(paths: paths).load().isEmpty else {
            throw MandroidError.message("Runtime preparation requires an empty test library")
        }
        _ = try RuntimeRecovery.recover(paths: paths)
        let tools = try Data(contentsOf: metadata.appendingPathComponent("tools-repository.xml"))
        for version in versions {
            let api = version.rawValue
            for flavor in flavors {
                let images = try Data(contentsOf: metadata.appendingPathComponent(flavor == .aosp ? "aosp-repository.xml" : "play-repository.xml"))
                let plan = try SDKRepository.plan(tools: tools, images: images, architecture: .current, flavor: flavor, version: version)
                let installer = RuntimeInstaller(paths: paths)
                guard installer.licensesAccepted(for: plan) else {
                    throw MandroidError.message("Selected runtime terms differ from the user's existing accepted terms. No new terms were accepted.")
                }
                let planURL = root.appendingPathComponent("plan-\(api)-\(flavor.rawValue).json")
                let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                try encoder.encode(plan).write(to: planURL, options: .atomic)
                if paths.isInstalled(for: flavor, version: version) {
                    print("REGRESSION_RUNTIME_EXISTS", api, flavor.rawValue); fflush(nil)
                    continue
                }
                print("REGRESSION_RUNTIME_INSTALL", api, flavor.rawValue, "bytes", plan.downloadSize); fflush(nil)
                try await installer.install(plan) { progress in
                    print("RUNTIME_PROGRESS", api, flavor.rawValue, progress.fraction, progress.message); fflush(nil)
                }
                print("REGRESSION_RUNTIME_READY", api, flavor.rawValue); fflush(nil)
            }
        }
    }
}
