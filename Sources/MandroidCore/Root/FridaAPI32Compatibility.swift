import Foundation

/// Magisk 26.4 defaults Zygisk to enabled on emulators when its DB key is absent.
/// API-32 Play guests need an explicit opt-out and a new boot before Frida spawn.
public enum FridaAPI32Compatibility {
    public static func applies(flavor: SystemImageFlavor?, version: AndroidVersion?, magisk: Bool,
                               architecture: HostArchitecture = .current) -> Bool {
        flavor == .googlePlay && version == .android12L && magisk && architecture == .arm64
    }

    public enum ZygiskSetting: Sendable { case emulatorDefault, enabled, disabled }

    public static func setting(from output: String) throws -> ZygiskSetting {
        switch output.trimmingCharacters(in: .whitespacesAndNewlines) {
        case "": return .emulatorDefault
        case "value=0": return .disabled
        case "value=1": return .enabled
        default: throw MandroidError.message("Unable to read the Zygisk configuration. Check Magisk before running Frida.")
        }
    }

    public static func query(binary: String) -> String {
        ShellQuoting.quote(binary) + " --sqlite " + ShellQuoting.quote("SELECT value FROM settings WHERE key='zygisk';")
    }

    public static func disable(binary: String) -> String {
        // Change exactly this setting; preserve grants, modules and all app data.
        "set -e; " + ShellQuoting.quote(binary) + " --sqlite "
            + ShellQuoting.quote("INSERT OR REPLACE INTO settings (key,value) VALUES ('zygisk',0);")
            + "; " + query(binary: binary)
    }
}
