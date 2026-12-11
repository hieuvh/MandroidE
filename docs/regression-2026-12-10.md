# Post-Design-Refactor Regression — 2026-12-10

Later API 32–34 work is recorded in the [additional regression report](regression-api32-34.md). Counts and limitations here belong to the initial run.

## Environment and data

Apple Silicon, macOS 27.2.1, 24 GB RAM. Test devices were **new AVDs with separate roots on this Mac**, not another physical Mac. No user userdata/accounts were copied. Installed SDK/images were shared read-only; tool caches were copied to test storage.

The baseline recorded sizes/SHA-256 for 542 existing library files. [Preservation](regression-evidence/2026-12-10/preservation.json) is public; private paths/hashes remain in `.research`. Android commands used owned serials and verified AVD names before mutations. No `adb kill-server`, `forward --remove-all`, or process-name emulator termination was used.

## Fixed defects

| Defect | Fix and evidence |
|---|---|
| Installed Magisk could not be opened because no Activity was found | Resolve MAIN/LAUNCHER and use `am start -n` with bounded Package Manager waits. Tests cover `isDefault=false`, time limits, invalid components, and launch errors. Real checks ran on API 31/35. |
| Rapid root/unroot hit `unable to connect for root: closed` | Retry temporary transport failures within a deadline, checking UID before each request. Report success only for the expected UID. Tests simulate disconnections; real sequence verified `0 → 2000 → 0`. |
| Concurrent sessions could choose the same port | Hold an external per-port console/ADB lease through the session lifecycle while checking live ports/AVD identity. Tests cover contention, alternate ports, and reuse after release. |
| Incomplete Magisk setup caused ineffective writable-system restarts | Check Magisk BusyBox before boot-hook installation and explain “Requires Additional Setup”. Tests require failure before boot modification. |
| Capture policy reported ready but Android 12 screenshots were denied | Hook API 31/32 surface creation/update, temporarily removing only FLAG_SECURE around original policy calls. Four JavaScriptCore tests cover inlining, arguments, device policy, and exception restoration. Real API 31/35 PNGs verify fixture pixels. Failed screenshots also clear temporary images. |

Profile schemas, migrations, userdata, and original SDK/images were unchanged.

## Runtime matrix

[Summary](regression-evidence/2026-12-10/summary.json). Available images were API 31 Google Play, API 35 Google Play, and API 35 AOSP. Configuration tests for API 32–34 were not represented as runtime journeys.

| Fresh device | Result | Evidence |
|---|---|---|
| Android 12 API 31 Google Play/Magisk 26.4 | All 17 milestones passed | [journey](regression-evidence/2026-12-10/play31-journey.json), [capture pixels](regression-evidence/2026-12-10/play31-capture.json) |
| Android 15 API 35 Google Play/Magisk 30.6 | All 17 milestones passed | [journey](regression-evidence/2026-12-10/play35-journey.json), [capture pixels](regression-evidence/2026-12-10/play35-capture.json) |
| Android 15 API 35 AOSP | All 17 milestones passed | [journey](regression-evidence/2026-12-10/aosp35-journey.json), [capture pixels](regression-evidence/2026-12-10/aosp35-capture.json) |

Each journey verified:

1. Boot/AVD identity, root UID, and ordinary Google Play adbd boundaries.
2. Fixture installation, 720 × 1280 video, accented/emoji Unicode paste, Android copy/cut.
3. FLAG_SECURE Activity capture with real colored PNG pixels.
4. `/system` visibility through ordinary ADB, reboot persistence, repeated activation, hidden marker while disabled, and retained marker after reenabling.
5. Frida spawn, Java hook, detach, three same-PID reattachments, fresh attach, real callbacks, and original behavior restoration.
6. Server stop, backup/clone, deletion of the **test source**, independent clone boot, new restore, and replacement restore preserving UUID/userdata/overlay markers.

API 31 used Frida 16.7.19 with main-thread deoptimization; API 35 used 17.31.1. Java hooks targeted only the fixture APK. Framework capture hooks were confined to disposable guests.

Two probes in separate roots simultaneously verified distinct devices on historical serials `emulator-5582` and `emulator-5584`: [parallel boots](regression-evidence/2026-12-10/parallel-boots.json). Those serials are evidence, not constants to reuse.

Capture hooks followed [AOSP WindowStateAnimator](https://android.googlesource.com/platform/frameworks/base/+/2fd87c6062b1/services/core/java/com/android/server/wm/WindowStateAnimator.java). The final version does not deoptimize `system_server`; an unstable deoptimization experiment was rejected and excluded from passing results.

Separate AOSP API 35 game-fixture checks used portrait 720 × 1280/320 DPI and landscape 1280 × 720/240 DPI with 8 GB userdata. Four touches, POINTER_DOWN/UP, independent WASD/mouse, camera/movement/fire/aim, rebase, and stream-stop release passed. [Game result](regression-evidence/2026-12-10/gaming.json).

## Native UI and build

A separate empty release-test library checked non-booting creation, saving a landscape preset at 1280 × 720/240 DPI/32 GB, all four `⌘1…⌘4` sections, and a readable/usable 920 pt window. Magisk opening and post-reboot display reconnect were exercised on Android 12/15. Earlier player/inspector, detach/dock, Play Store, and mouse-capture checks are in [design validation](design-refactor-validation.md).

Release build and `codesign --verify --strict` passed with ad-hoc signing. The final app reopened the test library and retained its preset. At this milestone, `dist/MandroidE.app` was updated and the previous bundle retained at `dist/MandroidE-before-regression-20261210.app`. This was not a Developer ID/notarized release.

All **130 Core + eight feature/design-system tests** passed, including three ADB transport variants. Capture JavaScript ran in JavaScriptCore rather than string-only checks.

## Reproduce

```bash
bash scripts/test.sh --no-parallel
bash scripts/build-display-smoke.sh
bash scripts/build-app.sh
```

Prepare APK/agent/clients using [FridaSmoke](../Tests/FridaSmoke/README.md), including separate Frida 16/17 venvs for API 31/35. Create a new root/profile using `--data-root`, name the profile with `Regression `, and complete Magisk/Shell approval in the test guest. Only in that disposable root, write `.regression-root` containing `disposable`. The wrapper rejects unmarked libraries/non-test UUIDs.

```bash
python3 scripts/test-regression-journey.py \
  --probe .build/release/MandroidEProbe \
  --root /absolute/path/to/disposable-data \
  --id UUID-OF-REGRESSION-PROFILE
swift scripts/check-regression-capture.swift /absolute/path/to/disposable-data/secure-display.png
```

Run archive journeys sequentially: the service blocks when another emulator is starting/offline and unverified. Backups use new names outside the root. Success deletes the source and leaves clones/restores; repeat from a fresh profile/root. JSON/PNG/logs remain in test storage. The wrapper never accepts stale client results after a new failure.

All test devices stopped, emulator/forward state was empty, and large disks/backups were removed only from three marked disposable roots. Logs/JSON/PNG/source and the original SDK/library were kept. [Cleanup](regression-evidence/2026-12-10/cleanup.json).

## Limits

- No Google sign-in or downloads through user accounts.
- No complete API 32–34, Intel, commercial-game, physical-trackpad, audio, or FPS/latency verification in this run.
- Native UI observations used dark appearance. A launch override did not change actual appearance. Full Light Mode, VoiceOver, Increase Contrast, and Reduce Transparency checks remained outstanding. Adaptive-color tests do not replace accessibility audits.
- Results apply only to the stated workflows, versions, and fixtures.
