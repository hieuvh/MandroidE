import Foundation

enum AndroidPackageLauncher {
    /// Launcher entries need not match DEFAULT. Resolve MAIN/LAUNCHER first, then start
    /// that exact component instead of relying on am start's implicit-intent matching.
    @MainActor static func open(_ package: String, attempts: Int = 12, retryDelay: Duration = .milliseconds(250),
                                run: @MainActor ([String]) async throws -> String) async throws {
        for attempt in 0..<max(1, attempts) {
            try Task.checkCancellation()
            let output = try await run(["shell", "cmd", "package", "resolve-activity", "--brief", "-a", "android.intent.action.MAIN",
                                        "-c", "android.intent.category.LAUNCHER", "-p", package])
            if let component = component(in: output, package: package) {
                let launch = try await run(["shell", "am", "start", "-n", component])
                guard !launch.contains("Error:") && !launch.contains("Error type") else { throw MandroidError.message(launch) }
                return
            }
            if attempt + 1 < attempts { try await Task.sleep(for: retryDelay) }
        }
        throw MandroidError.message("No launchable activity was found for \(package). Wait for Android to be ready and try again.")
    }

    static func component(in output: String, package: String) -> String? {
        output.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.first {
            $0.hasPrefix(package + "/") && $0.range(of: #"^[A-Za-z0-9_.]+/[A-Za-z0-9_.$]+$"#, options: .regularExpression) != nil
        }
    }
}
