# Changelog

## 0.11.0 — 2026-12-11

- Provide a complete English interface, menus, accessibility labels, progress messages, errors, and Java template comments.
- Translate first-party user, developer, architecture, design, validation, release, and community documentation, plus GitHub issue/PR templates.
- Preserve stored profile values, user-defined names, existing Android data, compatibility logic, and historical raw test evidence.
- Declare English as the app's development language and translate the microphone permission description.
- Add publication checks for English maintained surfaces, with explicit exceptions for historical evidence and Unicode fixtures.
- Include the MIT license, contribution/security/community/release guides, macOS CI, and publication scope checks from the initial public source.
- Use an original M monogram icon and exclude the unrelated local scanner, runtimes, AVDs, APKs, and signing keys without deleting local files.

## 0.10.4 — 2026-12-11

- Wrap Frida 17.31.1 ART API 32 ARM64 deoptimization in SuspendAll/ResumeAll, preserving bridge 7.1.0 thread-state transitions and restoring the API in `finally`.
- Validate interface/layout/version, prevent reentry, and retain Frida 16.7.19.
- Match the Java template to the version selected in the UI.
- Verify 20 cold boots, 100 spawns, 40 reattachments, and 420 callbacks on Google Play API 32 without native crashes. See [evidence and limitations](docs/frida-api32-deoptimization.md).

## 0.10.3 — 2026-12-11

- Add a Zygisk disable/cold restart action for Google Play API 32 while preserving userdata.
- Verify Frida 16.7.19 and pinned cache reuse to avoid unnecessary GitHub requests.
- See the [cold-spawn report](docs/frida-api32-cold-spawn.md).

## 0.10.2 — 2026-12-11

- Verify ART offset 336 / `0x150` on AOSP and Google Play API 32 ARM64.
- Add a layout-checking shim and main-thread Java template. See the [compatibility report](docs/frida-api32-compatibility.md).

## 0.10.1 — 2026-12-10

- Handle absolute mouse movement with zero deltas in FPS controls.
- Test combined controls in Valu using a separate test device. See the [test scope](docs/fps-game-testing.md).

## Earlier milestones

0.10 introduced FPS camera controls; 0.9 added hardware configuration and multitouch; 0.8 added backup/restore/clone; 0.7 added detachable displays; 0.6 added writable `/system`. Earlier versions introduced Frida and the embedded Android player. See the [validation history](docs/validation-history.md) and [documentation index](docs/README.md). Historical test counts do not represent the current suite.
