import Foundation

enum FridaJavaTemplate {
    static func android12LCompatibility() throws -> String {
        // The app carries the same source used by the live regression driver.
        let url = Bundle.main.url(forResource: "api32-compat", withExtension: "js", subdirectory: "Frida")
            ?? Bundle.module.url(forResource: "api32-compat", withExtension: "js", subdirectory: "Frida")
        guard let url else { throw CocoaError(.fileNoSuchFile) }
        return try String(contentsOf: url, encoding: .utf8)
    }

    static func android12L(legacy: Bool = false) throws -> String {
        let bridge = legacy
            ? "// Android 12L ARM64: client/server 16.7.19; Java is provided by the runtime."
            : "// Android 12L ARM64: client/server 17.31.1, frida-java-bridge 7.1.0.\n// Python API: bundle `import Java from 'frida-java-bridge'` with frida-compile."
        return try android12LCompatibility() + "\n" + bridge + "\n" + """
        // Keep this wrapper and your hooks in the SAME agent. Deoptimization may reduce performance.
        // Google Play API 32 with Magisk: disable Zygisk and cold-restart this VM first.
        Java.perform(() => {
          Java.scheduleOnMainThread(() => {
            const compatibility = MandroidEApi32.install(Java);
            if (!compatibility.applied) throw new Error('This template requires API 32 ARM64');
            Java.deoptimizeEverything();
            // Đặt các hook Java của bạn tại đây.
          });
        });
        """
    }
}
