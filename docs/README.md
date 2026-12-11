# MandroidE Documentation

Run commands from the repository root. Regression reports identify the environment, versions, and scope of each run. Historical results do not automatically apply to later builds. Maintained documentation is in English; raw logs, recordings, and Unicode fixture payloads remain verbatim.

## Usage and development

- [User guide](user-guide.md): devices, display, input, root, Frida, and data.
- [Architecture and state flow](architecture.md).
- [Design system and component catalog](design-system.md).
- [Contributing](../CONTRIBUTING.md), [security](../SECURITY.md), and [third-party licenses](../THIRD_PARTY.md).
- [Changelog](../CHANGELOG.md), [releasing](../RELEASING.md), and [open-source preparation](open-source-readiness.md).
- [English edition validation](english-edition.md).

## Features

- [Backup, restore, and clone](device-archives.md).
- [Crash recovery and resumable downloads](crash-recovery-downloads.md).
- [Hardware and multitouch](gaming-and-hardware.md).
- [FPS camera and mouse capture](fps-mouse-look.md).
- [FPS game testing](fps-game-testing.md).
- [Writable system verification](system-write-verification.md).
- [Frida with writable system](frida-after-system-write.md).

## Testing and evidence

- [Design regression](design-refactor-validation.md) and [structure review](design-structure-review.md).
- [Initial regression](regression-2026-12-10.md) and [API 32–34 journeys](regression-api32-34.md).
- [API 32 ART offset](frida-api32-compatibility.md), [Zygisk/cold spawn](frida-api32-cold-spawn.md), and [Frida 17 deoptimization](frida-api32-deoptimization.md).
- Journeys: [Frida](../Tests/FridaSmoke/README.md), [display results](../Tests/DisplaySmoke/RESULTS.md), and [game/hardware](gaming-and-hardware.md).
- [Validation history before publication](validation-history.md).

Keep AVDs, backups, accounts, and `.research` caches out of the repository. Public evidence uses test fixtures/devices and sanitized paths. Private originals remain outside Git.
