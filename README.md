# MandroidE

**A native macOS workspace for Android Emulator, Google Play, Magisk, and development tools.**

[User Guide](docs/user-guide.md) · [Documentation](docs/README.md) · [Changelog](CHANGELOG.md) · [Contributing](CONTRIBUTING.md)

MandroidE uses SwiftUI and AppKit to manage Android devices with separate data. Run Android inside the app, detach its display, or use the emulator's native window. Runtime components are downloaded from official upstream sources when needed. Android Studio is not required.

## Quick start

Build on **macOS 14 or later** with Xcode or compatible Command Line Tools providing **Swift 6**. Running a built app does not require a JDK, Android SDK Manager, or Homebrew. Allow at least 12 GB of free space for a Google Play device.

```bash
git clone https://github.com/hieuvh/MandroidE.git
cd MandroidE
bash scripts/build-app.sh
open dist/MandroidE.app
```

1. Select **Add Device**, choose Android 12, 12L, 13, 14, or 15, and select Google Play or AOSP.
2. Choose hardware and root settings. Review and accept Google's SDK terms when prompted to download a missing runtime.
3. Start the device, install an APK, or open the Play Store. Each device keeps its own apps and data.

## Features

| Area | Capabilities |
|---|---|
| Devices | Multiple profiles; RAM, CPU, display, DPI, and storage presets; one running device at a time |
| Display | Embedded H.264 player, detachable display, or native emulator window; mouse, keyboard, and clipboard |
| Android | Google Play with Magisk su, or AOSP with adb root; ADB tools and a private writable `/system` layer |
| Instrumentation | frida-server management, API 31/32 Java templates, screenshots, and root verification |
| Game controls | WASD, multitouch, FPS camera, fire/aim mapping, and input release on focus loss |
| Data | Backup, restore, clone, and confirmed deletion; shared runtimes |

## Workspace

```mermaid
flowchart LR
    Library[Device Library] --> Workspace[Selected Device]
    Workspace --> Overview[Overview]
    Workspace --> Configuration[Configuration]
    Workspace --> Controls[Controls]
    Workspace --> Tools[Tools]
    Overview --> Player[Android Display]
    Configuration --> Inspector[Inspector While Running]
    Controls --> Inspector
    Tools --> Inspector
```

Changing sections while Android runs keeps the player mounted and opens tools in an inspector. See the [design system](docs/design-system.md) and [architecture](docs/architecture.md).

## Support and limitations

- **0.11.0** provides an English interface, accessibility labels, app messages, and first-party documentation. Existing device names and data are preserved. Historical raw evidence and Unicode test inputs remain verbatim.
- Android runtime behavior has been tested on Apple Silicon. CI is configured for Apple Silicon and Intel builds and tests; Android runtime behavior on Intel remains unverified.
- Android API 31–35, Google Play and AOSP, are supported by the configuration. APK compatibility depends on ABI, Android version, and app requirements. Play Integrity and compatibility with every game or banking app are not guaranteed.
- macOS CI checks source, tests, and packaging. It does not replace Android journeys or physical mouse/trackpad testing. See [Actions](https://github.com/hieuvh/MandroidE/actions) for actual hosted results.
- The build script produces **ad-hoc signed development bundles**. CI artifacts are not Developer ID signed or notarized releases.
- Frida API 32 ARM64 uses the verified **17.31.1 + bridge 7.1.0** pair, with **16.7.19** retained as an alternative. Google Play with Magisk requires disabling Zygisk and performing a cold restart. See the [guide and limits](docs/frida-api32-deoptimization.md).

The Frida 17 fix passed **20 cold boots, 100 spawns, 40 reattachments, and 420 callbacks** without native crashes on the documented Google Play API 32 fixture. UI coverage and failed controls are recorded separately. These results do not establish compatibility with every APK or ROM.

## Data and security

Profiles, runtimes, and AVDs default to `~/Library/Application Support/MandroidE`. MandroidE does not manage Android Studio AVDs. Root, Frida, and disabling `FLAG_SECURE` affect security inside the Android guest. Backups contain account data and are not automatically encrypted. Read the [data guide](docs/user-guide.md#data-and-runtime-storage) and [security policy](SECURITY.md) before sharing logs or backups.

For isolated testing, launch the binary with an absolute `--data-root` path. Use disposable devices for destructive journeys. See [contributing](CONTRIBUTING.md).

## Development and testing

```bash
python3 scripts/check-publication.py
python3 scripts/check-english.py
python3 -m unittest discover -s Tests/Publication -p 'test_*.py' -v
python3 -m unittest discover -s Tests/FridaSmoke -p 'test_*.py' -v
bash scripts/test.sh --no-parallel
```

[macOS CI](.github/workflows/macos.yml) uses SHA-pinned actions and requires no Google account or signing secrets. Android journeys require separate tooling and disposable devices; see the [testing index](docs/README.md#testing-and-evidence).

## Community and license

- [Contributing](CONTRIBUTING.md): builds, tests, data boundaries, and pull requests.
- [Security](SECURITY.md): private reporting; [Code of Conduct](CODE_OF_CONDUCT.md): community expectations.
- [Releasing](RELEASING.md): repository scope, artifacts, signing, and release checks.
- [MIT License](LICENSE) for MandroidE's own code; [third-party licenses](THIRD_PARTY.md) for external components.

The unrelated local `google-one-scanner-macos/` project is excluded from this repository and source archives. `.research/`, runtimes, AVDs, APKs, caches, and signing keys are also excluded. Exclusion preserves files on disk.
