# Design and Structure Refactor Validation

Date: **2026-12-10**. Scope: native SwiftUI implementation of the design report, preserving Android functionality and data. Later fixes and deeper regression are recorded in the [regression report](regression-2026-12-10.md). Counts below describe the immediate post-refactor run.

## Changes

- Four sections: Overview, Configuration, Controls, Tools, with menu actions and `⌘1…⌘4`.
- Running Android retains its player while secondary sections open in an inspector.
- Adaptive color/spacing/typography tokens, status/notice/progress/shortcut/surface components, and light/dark catalog previews.
- Creation presets match RAM/CPU/display/storage. Custom hardware and game coordinates remain in disclosures.
- Feature presentation state/actions are grouped separately; `AppModel` retains composition, operation state, and forwarding properties.
- Core files are grouped by responsibility, with a tested writable-system configuration rule.
- Profile schemas, migrations, existing root/capture defaults, and render/input pipelines remain unchanged. The Full HD creation preset uses 4 GB RAM, four CPUs, and 16 GB only for new devices.

## Automated checks

```bash
bash scripts/test.sh
MANDROIDE_BUILD_APP_PATH="$PWD/dist/MandroidE-design.app" bash scripts/build-app.sh
```

All **119 Core + eight feature/design-system tests** passed, with additional parameterized preset/appearance cases. Localhost tests ran outside the sandbox after its initial fake-emulator port failure. The release build and strict ad-hoc signature verification passed. The first sandboxed dSYM step was blocked; the normal build completed. This was not a Developer ID/notarized release.

AppKit-resolved primary action contrast:

| Appearance | onAccent / accent contrast |
|---|---:|
| Aqua | 6.94:1 |
| Dark Aqua | 9.70:1 |

Both exceed the 4.5:1 regular-text target for this pair. This does not certify every screen's contrast.

## Native observations

The test app had a separate bundle identifier/data root and a fresh AVD using installed runtimes, without user userdata/accounts.

| Workflow | Observation |
|---|---|
| Missing runtime | Setup guidance present; Start disabled |
| Creation | Correct Full HD preset; empty name showed validation/disabled creation |
| Save hardware | Non-booting profile saved at 1920 × 1080; JSON verified |
| Navigation | All `⌘1…⌘4` sections worked |
| Android 15 Google Play | Booted with 1280 × 720 video |
| Running configuration | Inspector beside player; RAM/CPU/display locked with explanations |
| Inspector navigation | Configuration → Controls → Tools retained the running session |
| Detach/dock | `⌘⇧D` moved/docked the same video |
| Play Store | Tools opened the store; video updated after docking |
| Game/FPS | `⌘⇧G` toggled overlay; F9 captured; Escape released and restored the capture label |
| Stop/quit | Stopped state, closed test app, no owned emulator/forward remained |

An action inventory found all pre-refactor AppModel actions preserved. Existing Core Swift files matched byte-for-byte after moving; the new rule lived in a separate file.

## Limits at this milestone

- Native observations used dark appearance. Primary colors were tested light/dark, but a full Light Mode/Increase Contrast/Reduce Transparency journey was not completed.
- VoiceOver and every minimum 920 × 650 layout were not fully audited.
- This smoke did not reinstall Magisk/Frida, enable `/system`, or perform Android backup/restore end-to-end; existing Core coverage remained.
- FPS, latency, audio, and commercial games were not measured here.
- Full language conversion and community documents were outside this refactor. They were subsequently completed for the [English edition](english-edition.md).
