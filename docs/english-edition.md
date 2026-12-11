# English Open-Source Edition — 0.11.0

Version **0.11.0 (build 17)** provides English across the maintained MandroidE interface and first-party documentation. It retains the existing runtime functionality and data formats.

## Scope

- Menus, workspace sections, forms, presets, tooltips, accessibility labels, dialogs, status/progress text, errors, and Java template comments.
- Core download/install/session/archive/root/capture messages and generated shell diagnostics.
- App language metadata and microphone permission description.
- Canonical README and matching `README.en.md`, user/developer/design/architecture guides, historical-report prose, community/release/security documents, and GitHub templates.
- `scripts/check-english.py` and macOS CI detect returning Vietnamese copy in maintained files. This is a focused regression check, not a general language detector.

Persisted enum raw values, Codable keys, profile/archive formats, device names chosen by users, tool pins, ART compatibility logic, and storage paths are unchanged. Existing data requires no migration for this language change. System dialogs and upstream Android interfaces follow their own language settings.

Raw logs, JSON evidence, recordings, and Unicode fixture payloads remain verbatim. They may contain Vietnamese from older builds. The surrounding English reports explain their results and limits. The unrelated local scanner remains outside the repository.

## Verification

Validation on **2026-12-11–12**, using Apple Silicon:

| Check | Result |
|---|---|
| Clean source-only Git clone | Passed without original caches, SDKs, scanner, or user data |
| Publication and English-copy gates | Passed |
| Python tests | 12 publication + three Frida tests passed |
| Swift tests, serial | 141 Core + 16 feature tests passed |
| actionlint | Passed |
| Clean release build | Passed; strict ad-hoc signature and matching licenses/shim |
| App language metadata | English development region/localization verified |
| Native UI | Four sections, creation form, and empty-name validation verified |
| Preservation | 955 regular scanner files, 542 user-library files, and seven original app files retained SHA-256, size, and mtime; none added/lost |

The source review found only presentation-string/comment changes in Swift, plus updated error expectations in tests/probes. The API 32 compatibility shim is unchanged. Source history retains the previous Vietnamese edition.

Native checks used a separate bundle ID and canary root with one QA profile, no SDK, and no userdata. The observed outer window was 920 × 702 pt. Empty names showed an English error and disabled creation; cancelling left the QA profile byte-for-byte unchanged. Screenshots revealed a truncated quick-action label, which was shortened to **Screenshot** and reverified in the final build. Test app processes were stopped by owned PID. Clipboard contents were not changed.

The primary computer-use connection expired. Native macOS accessibility and window capture completed the stated checks through a fallback. Early attempts with an unavailable window did not pass validation and were not counted; the final semantic-label checks did. No Android guest was booted or deleted.

Evidence: [summary](english-edition-evidence/verification.json), [Swift tests](english-edition-evidence/swift-tests.log), [Python publication tests](english-edition-evidence/publication-tests.log), [Frida Python tests](english-edition-evidence/frida-python-tests.log), and [clean release build](english-edition-evidence/release-build.log).

### Interface captures

These show a disposable QA profile, not a running Android session:

- [Overview](english-edition-evidence/overview.png)
- [Configuration](english-edition-evidence/configuration.png)
- [Controls](english-edition-evidence/controls.png)
- [Tools with corrected Screenshot label](english-edition-evidence/tools.png)
- [New Device form](english-edition-evidence/new-device.png)

### Limits

Android/Frida journeys were not repeated for a presentation-language change. Historical matrices retain their original scope. Intel runtime, full Light Mode/VoiceOver coverage, and physical input testing remain outside this run. Numeric/date formatting still follows macOS region settings. The new English app is built separately; the existing local app and library remain intact. It is an ad-hoc development build, not notarized.

Hosted CI status is available separately in [Actions](https://github.com/hieuvh/MandroidE/actions). Local checks do not imply a successful hosted run.
