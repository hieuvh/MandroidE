# Open-Source Preparation — 2026-12-11

**Historical preparation milestone:** MIT licensing, community/release documentation, English/Vietnamese READMEs, and macOS CI were added, with scanner/runtime data excluded from Git. No repository or remote was created during that preparation run. The repository was subsequently published at [hieuvh/MandroidE](https://github.com/hieuvh/MandroidE). The [English edition](english-edition.md) supersedes the earlier language scope.

## Changes

- [MIT](../LICENSE) for project-owned content and [third-party boundaries](../THIRD_PARTY.md).
- [Contributing](../CONTRIBUTING.md), [security](../SECURITY.md), [community rules](../CODE_OF_CONDUCT.md), [changelog](../CHANGELOG.md), [releasing](../RELEASING.md), and issue/PR templates.
- A concise README, English version, workspace diagram, separate [user guide](user-guide.md), and [validation history](validation-history.md).
- `.gitignore`, `.gitattributes`, and publication checks excluding the scanner, APKs, environments/caches, runtimes, AVDs, backups, and signing keys, while retaining four required compression fixtures.
- Sanitized public evidence with private originals outside Git. An original M monogram replaced SF Symbol icon export, following [Apple guidance](https://developer.apple.com/design/human-interface-guidelines/sf-symbols).

## Local verification at that milestone

| Check | Result |
|---|---|
| Clean Git clone of publication scope | Passed without original build/research/SDK/scanner caches |
| Publication scope and local Markdown links | Passed; bounded credential/path checks without printing secrets |
| Publication tests | Nine passed, including force-tracked exclusions and preserved ignored files |
| Frida Python tests | Three passed |
| Serial Swift suite | 141 Core + 16 feature passed |
| YAML and actionlint 1.7.12 | Passed |
| Release build from clean clone | Passed; strict ad-hoc verification and matching MIT/notices/shim |
| Scanner | 958/958 files unchanged in hash/size/mtime |
| User library | 542/542 files unchanged in hash/size/mtime |
| Existing local app | 7/7 files unchanged; no app/AVD launch |

An initial parallel Swift run failed to acquire an emulator fixture port. That test passed alone, and the full serial suite passed. Standard commands/CI use `--no-parallel` for predictable IPC scheduling without removing tests or overwriting failure evidence. [Initial log](open-source-evidence/swift-tests-parallel-first.log), [serial log](open-source-evidence/swift-tests-serial.log).

Evidence: [summary](open-source-evidence/verification.json), [publication tests](open-source-evidence/publication-tests.log), [Frida Python](open-source-evidence/frida-python-tests.log), [build](open-source-evidence/release-build.log), [preservation](open-source-evidence/preservation.json).

## CI and release boundaries

The [workflow](../.github/workflows/macos.yml) configures macOS 15 Apple Silicon/Intel, SHA-pinned actions, and read-only contents access. It checks source, tests, release build, signature/resources, and development artifacts with checksums. It does not boot AVDs or use Google accounts/signing secrets.

At the preparation milestone, **no hosted workflow had run**, because publication had not occurred. Current hosted results must be read from [Actions](https://github.com/hieuvh/MandroidE/actions). Local clean-checkout results are separate evidence. Private vulnerability reporting requires maintainer setup. Intel Android runtime and UI/Android journeys were not repeated for source preparation. Ad-hoc builds are not Developer ID signed/notarized.

The verified source archive was generated with `git archive` from a temporary Git snapshot, without private Git metadata, scanner files, APKs, or userdata. Excluded local data remained on disk. The user-deleted AVD was not recreated.
