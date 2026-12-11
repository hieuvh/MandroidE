# Contributing to MandroidE

MandroidE uses Swift 6, SwiftUI/AppKit, and Swift Package Manager. Clone [the repository](https://github.com/hieuvh/MandroidE), open a terminal in the directory containing `Package.swift`, and run the commands below. Building the app and running unit tests do not require Android Studio, Java, or Homebrew.

## Requirements

- macOS 14 or later; Xcode or compatible Command Line Tools with Swift 6 and the macOS SDK.
- Git and Python 3.9 or later for publication checks and Python tests.
- Android runtime testing has been performed on Apple Silicon. CI build/test coverage for Intel does not establish emulator runtime compatibility on Intel.

```bash
swift --version
python3 scripts/check-publication.py
python3 scripts/check-english.py
python3 -m unittest discover -s Tests/Publication -p 'test_*.py' -v
python3 -m unittest discover -s Tests/FridaSmoke -p 'test_*.py' -v
bash scripts/test.sh --no-parallel
MANDROIDE_BUILD_APP_PATH="$PWD/dist/MandroidE-dev.app" bash scripts/build-app.sh
```

The standard Swift command runs the entire suite serially to keep IPC fixture scheduling predictable. Use `bash scripts/test.sh` for an additional parallel run when relevant. Core tests open localhost sockets and start fixture processes. If a sandbox blocks these operations, run the suite in a normal terminal. Unit tests do not boot AVDs or use your Android library.

## UI and Android testing

Use a separate data root and always pass an absolute path when launching the binary:

```bash
mkdir -p .research/manual-ui
dist/MandroidE-dev.app/Contents/MacOS/MandroidE \
  --data-root "$PWD/.research/manual-ui"
```

Create devices and install APKs only in disposable test roots. Keep devices containing accounts or valuable data out of deletion, restore, root, `/system`, and Frida journeys. See the [testing index](docs/README.md#testing-and-evidence). Frida smoke tests additionally require Android/JDK tooling and matching clients; app builds do not.

For UI changes, check light/dark appearances, a 920 × 650 window, keyboard navigation, a narrow inspector, empty/error states, and input release when switching sections or losing focus. See the [design system](docs/design-system.md).

## Change guidelines

- Scope sessions, ADB forwards, and cleanup to the device and PID owned by the operation. Avoid `adb kill-server`, `killall`, and whole-library deletion.
- Preserve backward compatibility when changing schemas, archives, transactions, or data paths. Include meaningful preservation and rollback tests.
- Changes to Magisk, Frida, bridge, scrcpy, or ART pins require upstream/checksum verification and relevant Android journeys. Unit tests do not prove compatibility with every ROM or APK.
- State exactly what was verified and what was not run. Add tests for meaningful behavior or regressions, rather than tests that repeat implementation details.
- Write maintained UI, messages, comments, documentation, and templates in English. Keep Unicode test payloads and historical raw evidence intact; explain these exceptions when adding them.
- Update `CHANGELOG.md` and relevant documentation when user-visible behavior changes.

## Pull requests and issues

Keep each PR focused. Describe the problem, resulting behavior, and validation commands. Runtime reports should include app version, macOS/CPU, Android API/revision/flavor, root configuration, and reproduction steps on a disposable device.

Do not attach userdata, accounts, device backups, APKs you cannot redistribute, or unsanitized logs. Report security issues through [SECURITY.md](SECURITY.md). Follow the [Code of Conduct](CODE_OF_CONDUCT.md).

## Repository scope and license

Contributions to MandroidE are released under the [MIT License](LICENSE). Third-party content retains its [upstream terms](THIRD_PARTY.md). Submit only content you have permission to contribute. No separate CLA is required.

The unrelated local `google-one-scanner-macos/` project is excluded from Git and source archives. `.research/`, `.build/`, `dist/`, runtimes, AVDs, and signing keys are outside the publication scope. Do not force-add them. `check-publication.py` also inspects tracked files, including files newly covered by `.gitignore`.
