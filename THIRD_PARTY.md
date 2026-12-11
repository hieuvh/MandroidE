# Third-Party Components and Licenses

The [MIT License](LICENSE) covers MandroidE code and documentation created by project contributors. It does not relicense Android SDK components, APKs, separately downloaded tools, system libraries, or game content shown in test evidence.

| Component | Repository/app distribution | Source and license |
|---|---|---|
| scrcpy-server 5.0.1 | Downloaded when using the embedded display; app includes notice and license | [Upstream v5.0.1](https://github.com/Genymobile/scrcpy/tree/v5.0.1), Apache-2.0; [bundled license](Resources/Apache-2.0-scrcpy.txt) |
| Magisk 26.4 / 30.6 | Downloaded from official releases; APKs/ramdisks are not committed | [Magisk](https://github.com/topjohnwu/Magisk), GPL-3.0; [v26.4 license](https://github.com/topjohnwu/Magisk/blob/v26.4/LICENSE) |
| frida-server / frida-inject | Downloaded by version/ABI; no global Python client is bundled | [Frida 17.31.1 COPYING](https://github.com/frida/frida/blob/17.31.1/COPYING), wxWindows Library Licence 3.1; [Frida 16.7.19 COPYING](https://github.com/frida/frida/blob/16.7.19/COPYING) |
| frida-java-bridge 7.1.0 | npm dependency of the test fixture; `node_modules` and generated agents are excluded | [Pinned source](https://github.com/frida-packages/frida-java-bridge/tree/f9d1620947f926fa0f5c8ba2095666be74fb2e36); package declares `LGPL-2.0 WITH WxWindows-exception-3.1` |
| libarchive, SwiftUI/AppKit, AVFoundation, Hypervisor.Framework | Provided by macOS/SDK; system libraries are not redistributed | Respective vendor licenses and terms |
| Android Emulator, Platform Tools, system images | Downloaded from Google after the user accepts the applicable terms | [Android SDK terms](https://developer.android.com/studio/terms); outside MandroidE's MIT license |

The app bundles [ThirdPartyNotices.txt](Resources/ThirdPartyNotices.txt). Tool checksums are maintained in source and runtime receipts. Version changes require reviewing source, licenses, checksums, and runtime behavior.

The app icon is an original geometric M monogram drawn in `scripts/generate-icon.swift`. SF Symbols are used only in interface controls and are not exported as the app icon or logo. See [Apple's guidance](https://developer.apple.com/design/human-interface-guidelines/sf-symbols). The repository does not distribute SF Symbols fonts or asset collections.

Project-owned fixtures live in `Tests/`. The two ZIP and two gzip/XZ fixtures in `Tests/MandroidCoreTests/Fixtures/` test decompression and are not runtimes or APK distributions. Images/videos in `docs/` record test environments; third-party game/interface rights remain with their owners. Historical raw evidence may retain the language used by the tested build.

The separate local `google-one-scanner-macos/` project is outside this repository. Its APKs, caches, Python environment, and data must not enter source archives or app releases. Review the exact version's redistribution terms before adding any other third-party binary.
