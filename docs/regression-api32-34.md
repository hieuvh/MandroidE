# API 32–34 Runtime Regression — 2026-12-10

**2026-12-11 update:** the [API 32 ART-offset fix](frida-api32-compatibility.md) subsequently passed spawn/hook/reattach matrices on AOSP and Google Play. This report preserves the earlier results.

Six AOSP/Google Play configurations were exercised and **four defects fixed**. API 33–34 passed all 17 milestones; both API 32 configurations passed 16/17, failing Frida Java compatibility. Capture passed on all six images; game input passed on all three APIs. **142 Swift tests** passed. [Summary](regression-evidence/api32-34-2026-12-10/summary.json).

## Environment and preservation

Apple Silicon, macOS 27.2.1, 24 GB RAM. Six new AVDs used separate roots on the same Mac, rather than separate physical Macs. SDK tooling was copied into test storage, and RuntimeInstaller installed six official ARM64 images. No original userdata/accounts were used. License content matched previously accepted terms; no new terms were accepted.

The baseline recorded SHA-256, size, and mtime for 542 original library files. Private paths/hashes stayed in `.research`. Emulator **37.3.10.0**, platform-tools **37.0.3**: [environment](regression-evidence/api32-34-2026-12-10/runtime-environment.json), [image revisions/checksums](regression-evidence/api32-34-2026-12-10/runtime-metadata.json).

The final comparison confirmed **542/542 unchanged**, with none added/lost. [Preservation](regression-evidence/api32-34-2026-12-10/preservation.json). During UI smoke, automation once relaunched the candidate without `--data-root`; it was stopped before further action. The final comparison includes the period after that event.

## Fixed defects

| Defect | Fix and verification |
|---|---|
| AOSP API 32 install failed despite a valid checksum: `ditto` could not read a 4,306,501,632-byte ZIP64 `system.img` | Use `/usr/bin/unzip` after listing/validating paths, retaining checksum and transaction checks. All six real images installed. Streaming ZIP64 fixture checks content/executable permissions; traversal fails before creating extraction directories. |
| First ext4 backing mount sometimes lacked `/dev/block/loop…` on API 32 | Retry only a missing loop node, at most ten times with 0.2-second intervals. Preserve the backing image; other errors fail immediately. Tests cover bounded waits, preservation, and no retry for permission errors. Real layers passed reboot/repeated activation. |
| Android 13 reported ready capture policy but protected PNG content remained black | Hook API 31–34 surface creation/update callers to cover ART-inlined paths, temporarily mask only FLAG_SECURE, and invoke the original policy. API 33 colored pixels changed from 0/921,600 to 754,471/921,600. JavaScriptCore tests verify arguments, device policy, and flag restoration after exceptions on all four APIs. |
| Header/status/tabs wrapped in a narrow inspector layout | Use a two-row header and replace tabs with a section menu when needed. Native checks used a 275 pt content column: all four sections, menu navigation, ⌘2, and ⌘1 worked while video continued. |

Journeys now check actual pixels before marking capture passed, rather than relying on injector readiness. Schemas, migrations, original SDKs, and existing userdata were unchanged. Surface paths were checked against AOSP [Android 13](https://android.googlesource.com/platform/frameworks/base/+/android-13.0.0_r1/services/core/java/com/android/server/wm/WindowStateAnimator.java) and [Android 14](https://android.googlesource.com/platform/frameworks/base/+/android-14.0.0_r1/services/core/java/com/android/server/wm/WindowStateAnimator.java). `system_server` was not deoptimized.

## Results

| ARM64 image | Journey | Colored capture pixels / 921,600 | Evidence |
|---|---|---:|---|
| API 32 AOSP r2 | **16/17; Frida Java failed** | 712,656 | [journey](regression-evidence/api32-34-2026-12-10/aosp32-journey.json), [pixels](regression-evidence/api32-34-2026-12-10/aosp32-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/aosp32-secure-display.png) |
| API 32 Google Play/Magisk 26.4 r4 | **16/17; Frida Java failed** | 757,875 | [journey](regression-evidence/api32-34-2026-12-10/play32-journey.json), [pixels](regression-evidence/api32-34-2026-12-10/play32-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/play32-secure-display.png) |
| API 33 AOSP r2 | 17/17 passed | 754,471, post-fix retest | [journey](regression-evidence/api32-34-2026-12-10/aosp33-journey.json), [pixels](regression-evidence/api32-34-2026-12-10/aosp33-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/aosp33-secure-display.png) |
| API 33 Google Play/Magisk 26.4 r9 | 17/17 passed | 718,385 | [journey](regression-evidence/api32-34-2026-12-10/play33-journey.json), [pixels](regression-evidence/api32-34-2026-12-10/play33-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/play33-secure-display.png) |
| API 34 AOSP r4 | 17/17 passed | 665,495 | [journey](regression-evidence/api32-34-2026-12-10/aosp34-journey.json), [pixels](regression-evidence/api32-34-2026-12-10/aosp34-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/aosp34-secure-display.png) |
| API 34 Google Play/Magisk 26.4 r14 | 17/17 passed | 713,294 | [journey](regression-evidence/api32-34-2026-12-10/play34-journey.json), [pixels](regression-evidence/api32-34-2026-12-10/play34-capture.json), [PNG](regression-evidence/api32-34-2026-12-10/play34-secure-display.png) |

Every configuration checked boot/AVD identity; AOSP root/unroot or Google Play adbd UID 2000 versus su UID 0; APK install; 720 × 1280 video; Unicode/emoji paste, copy, and cut; FLAG_SECURE capture; `/system` visibility through regular ADB, reboot persistence, repeated activation, disable/reenable; Frida spawn, hook, detach, three same-PID reloads and fresh attach; server stop; backup/clone/source deletion; independent clone boot; restore-as-new; and replacement restore preserving UUID.

AOSP API 33's data journey completed before an external pixel check found the black image. After the fix, `regression-capture` retested its clone. These remain separate runs; the old PNG was not relabeled as passed.

## Historical API 32 Frida failures

On both API 32 images, Frida 17.31.1/bridge 7.1.0 passed spawn, Java hooks, and original behavior after detach but crashed ART on same-PID reattachment. This milestone failed despite a working UID 0 daemon/client connection.

16.7.19 encountered spawn/SELinux timeouts on AOSP. On Google Play, deoptimization could not determine Instrumentation offsets; omitting it still failed the fixture's original-return-value check. AOSP 17.16.4/bridge 7.0.13 failed intercepting ART. Disable-preload and USAP-off experiments did not fix this and were not adopted. SELinux remained Enforcing in data journeys.

At that time the UI displayed API 32 compatibility information while retaining version/server controls. No complete Java configuration had passed for these two images. These historical failures are superseded by later reports, not erased. [AOSP investigation](regression-evidence/api32-34-2026-12-10/aosp32-frida-investigation.json), [Google Play investigation](regression-evidence/api32-34-2026-12-10/play32-frida-investigation.json), [official 17.16.4 release](https://github.com/frida/frida/releases/tag/17.16.4). Clients/bridges were installed separately without global changes.

## Game and release checks

AOSP API 32, 33, and 34 passed portrait 720 × 1280/320 DPI and landscape 1280 × 720/240 DPI with 8 GB userdata: four touches, WASD, FPS camera/fire/aim, rebase, and complete release on shutdown. [API 32](regression-evidence/api32-34-2026-12-10/gaming32.json), [API 33](regression-evidence/api32-34-2026-12-10/gaming33.json), [API 34](regression-evidence/api32-34-2026-12-10/gaming34.json); logs sit beside the JSON files.

0.10.1 (build 13) was promoted to `dist/MandroidE.app`, with strict ad-hoc verification and a prior copy at `dist/MandroidE-before-api32-34-20261210.app`. The test app used a separate bundle ID; unsigned executable copies matched the delivered binary. [Build](regression-evidence/api32-34-2026-12-10/build.json), [native smoke](regression-evidence/api32-34-2026-12-10/native-release-smoke.json). Narrow layout was checked by resizing columns within a 1080 pt window, not by a claimed 920 pt window run.

The final suite had 134 Core and eight feature/design-system tests, including API 31–34 capture parameters and transient/permanent loop-node failures. JavaScript fixtures executed in JavaScriptCore.

## Reproduce and cleanup

Use a separate prepared runtime/root, a profile beginning `Regression `, and `.regression-root` containing `disposable`. Complete Magisk/Shell setup in the test Google Play AVD. Never pass the original library root.

```bash
bash scripts/test.sh --no-parallel
python3 scripts/test-regression-journey.py \
  --probe .build/debug/MandroidEProbe \
  --root /absolute/path/to/disposable-data --id UUID-OF-TEST-PROFILE
swift scripts/check-regression-capture.swift /absolute/path/to/disposable-data/secure-display.png
python3 scripts/test-gaming.py \
  --probe .build/debug/MandroidEProbe --apk .research/gaming-smoke/apk/probe.apk \
  --api 32 --runtime-root /absolute/path/to/test-runtime --work-dir /absolute/path/to/new-test-output
```

Repeat game checks with `--api 33` or `34`. The wrapper normally continues data checks after a Frida failure, retaining `passed=false` and nonzero final exit. `--no-continue-frida-failure` stops early. The direct probe stops early unless given `--continue-frida-failure`. AVD and client/server versions are verified before fixture installation.

Archive journeys run sequentially with fresh backup names outside the data root. Success deletes the test source and leaves clones/restores; a fresh profile/root is needed to repeat from scratch. Cleanup is limited to marked disposable roots. All test apps/AVDs stopped, ADB/forwards were empty, six journey disks/backups and UI AVD were removed, and six newly downloaded images were cleared. Metadata, receipts, tool caches, JSON, PNG, and logs remain. Original SDK/userdata remained intact. [Cleanup](regression-evidence/api32-34-2026-12-10/cleanup.json).

## Limits

No Google login or user accounts/data were used. This does not establish every APK, commercial game, Intel runtime, physical trackpad, audible output, or FPS/latency. Earlier Light Mode/accessibility limits still apply. The local app was ad-hoc signed, not Developer ID signed/notarized.
