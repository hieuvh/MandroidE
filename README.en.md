# MandroidE

**A native macOS workspace for Android Emulator, Play Store, Magisk and development tools.**

[Tiếng Việt](README.md) · [User guide (Vietnamese)](docs/user-guide.md) · [Documentation](docs/README.md) · [Changelog](CHANGELOG.md)

MandroidE uses SwiftUI/AppKit to manage isolated Android devices, with an embedded H.264 player, detachable display and the emulator's native window. Runtime components are downloaded from official upstream sources when needed.

## Build and run

Requires macOS 14+ and Xcode or compatible Command Line Tools with Swift 6. Building the app does not require Android Studio, Java or Homebrew. Leave at least 12 GB free for a Google Play device.

```bash
bash scripts/build-app.sh
open dist/MandroidE.app
```

Add a device, choose Android 12–15 and Google Play or AOSP, then review the runtime licenses and start it. Google Play supports Magisk su; AOSP supports adb root. Each device has separate data. One device runs at a time.

Features include keyboard/mouse/clipboard input, WASD and multitouch, FPS controls, per-device writable `/system`, Frida tools, and backup/restore/clone.

## Support and limits

The current app version is 0.10.4 and the UI is in Vietnamese. Android runtime behavior has been tested on Apple Silicon. CI is configured to build/test Apple Silicon and Intel; Android runtime on Intel remains unverified. App bundles produced by the build script/CI are ad-hoc signed development artifacts, not notarized releases.

The Frida 17 API-32 fix passed 20 cold boots, 100 spawns and 40 reattachments on the documented Google Play ARM64 fixture. This does not guarantee compatibility with every app, ROM or Magisk module. See the [matrix and limitations](docs/frida-api32-deoptimization.md).

Data defaults to `~/Library/Application Support/MandroidE`. Root, Frida and the option to disable `FLAG_SECURE` affect security inside the Android guest. Backups contain account data and are not automatically encrypted. Use a separate absolute `--data-root` for disposable testing; do not share userdata or private logs.

## Development

```bash
python3 scripts/check-publication.py
python3 -m unittest discover -s Tests/Publication -p 'test_*.py' -v
python3 -m unittest discover -s Tests/FridaSmoke -p 'test_*.py' -v
bash scripts/test.sh --no-parallel
```

See [contributing](CONTRIBUTING.md), [architecture](docs/architecture.md), [design system](docs/design-system.md), [security reporting](SECURITY.md), [community rules](CODE_OF_CONDUCT.md) and [release instructions](RELEASING.md). Detailed technical documents are currently in Vietnamese.

## License and repository scope

MandroidE's own code and documentation are under the [MIT License](LICENSE). External tools and SDK components retain their [upstream licenses](THIRD_PARTY.md).

The unrelated local `google-one-scanner-macos/` directory, downloaded APKs, runtime images, AVDs, caches and signing keys are excluded from Git and source archives. Exclusion does not delete the local files.
