# Frida 17 Deoptimization on Google Play API 32 — 2026-12-11

Historical validation of **MandroidE 0.10.4 (build 16)**. The fix passed **20 cold boots, 100 spawns, 40 reattachments, and 420 Java callbacks** with no native crashes. **157 Swift and three Python tests** passed. All **542 original library files** retained their hashes, sizes, and mtimes. The user deliberately deleted the test AVD after the native matrix; it was not recreated. UI checks covered version selection and copy notices, without repeating the server/VM journey through the UI.

## Cause and controls

This crash was separated from the [earlier Zygisk problem](frida-api32-cold-spawn.md). Zygisk was explicitly disabled and the guest cold-booted. Disassembly still verified Instrumentation offset **336 / `0x150`**.

[Android 12L ART instrumentation.cc](https://android.googlesource.com/platform/art/+/android-12.1.0_r1/runtime/instrumentation.cc) requires exclusive mutator-lock ownership in `UpdateStubs` before changing instrumentation and walking thread stacks. [ThreadList::SuspendAll/ResumeAll](https://android.googlesource.com/platform/art/+/android-12.1.0_r1/runtime/thread_list.cc) provides that suspension and ownership. Bridge **7.1.0** calls deoptimization through `withRunnableArtThread`, but its API ≥30 branch does not wrap native instrumentation with suspend/resume. The bridge already uses this pair inside the same thread-state mechanism for class-loader enumeration. [Analysis and source hashes](regression-evidence/frida-api32-deopt-2026-12-11/art-lock-analysis.json).

The fixture added two pure Java threads continuously changing stack depth. They start before deoptimization and never call JavaScript. With the old shim, the control crashed on the first spawn: ART found an invalid frame while walking `Probe-deopt-0`, followed by SIGSEGV in the dump path after abort. With the same APK, agent, client/server, VM, and Java load, the suspend/resume shim passed two cold boots, 20 spawns, and four reattachments without native crashes. Failed controls are retained separately and excluded from the passing matrix: [old-shim summary](regression-evidence/frida-api32-deopt-2026-12-11/stress-original-control/summary.json), [crash](regression-evidence/frida-api32-deopt-2026-12-11/stress-original-control/cold-01-all-crashes.txt), [suspend/resume control](regression-evidence/frida-api32-deopt-2026-12-11/stress-suspend-all-control/summary.json).

## Fix

[api32-compat.js](../Sources/MandroidE/Resources/Frida/api32-compat.js) still invokes the original wrapper so the bridge manages VM and thread-state transitions. Inside its native callback, the shim calls `SuspendAll`, rechecks the Instrumentation flag, enables deoptimization if necessary, deoptimizes, and calls `ResumeAll` in `finally`. It calls no Java APIs during suspension. An outer `finally` restores the original native API even on failure. Reentry is rejected before a second lock acquisition.

The template accepts only API 32 ARM64, eight-byte pointers, and pinned versions **17.31.1 / 16.7.19**. The Frida 17 branch additionally checks that suspend/resume functions belong to `libart.so` and ThreadList is non-null. Unverified versions are rejected before wrapper replacement to avoid nested locking with future bridges. The verified Frida 17 bridge is **7.1.0**. Frida 16 retains its previously verified behavior.

Only the current agent's wrapper changes. No bytes are written directly to ART objects or system binaries. Deoptimization and hook installation remain on the main thread. Deoptimization may reduce performance and persist after detach until process restart. Restoring original Java behavior does not prove ART optimization state has been restored.

## Cold-boot matrix

Separate Google Play API 32 ARM64 r4 device; emulator 37.3.10; platform-tools 37.0.3; two CPUs, 2 GB RAM; Magisk core/ramdisk 26.4; Zygisk off; SELinux Enforcing. Fingerprint `SE1B.240122.005/11418786`; ART build ID `2b417e2566f5eb686666666b6ee952ea`. Manager APK 30.6 remained from earlier controls and was not the running core version. SELinux and USAP were unchanged.

| Configuration | Cold boots | Spawns | Reattachments | Java callbacks | Native crashes |
|---|---:|---:|---:|---:|---:|
| Writable `/system`, normal | 5 | 25 | 10 | 105 | 0 |
| Writable `/system`, two Java workers | 5 | 25 | 10 | 105 | 0 |
| Stock `/system`, normal | 5 | 25 | 10 | 105 | 0 |
| Stock `/system`, two Java workers | 5 | 25 | 10 | 105 | 0 |
| **Total** | **20** | **100** | **40** | **420** | **0** |

[Summary and input hashes](regression-evidence/frida-api32-deopt-2026-12-11/summary.json). Per-mode summaries: [writable normal](regression-evidence/frida-api32-deopt-2026-12-11/writable-normal/summary.json), [writable stress](regression-evidence/frida-api32-deopt-2026-12-11/writable-stress/summary.json), [stock normal](regression-evidence/frida-api32-deopt-2026-12-11/stock-normal/summary.json), [stock stress](regression-evidence/frida-api32-deopt-2026-12-11/stock-stress/summary.json). Only each iteration's final Frida-ready boot counts; preparation restarts for `/system` mode changes do not.

Each iteration required a fresh boot ID and the existing userdata marker. Every resumed spawn had a fresh PID belonging to the fixture. Each session checked offset, `suspendAll: true`, Frida version, original baseline, three uniquely tokened callbacks, Activity-visible hooked results, and restored original behavior in the same PID after unload/detach. The driver recorded hashes of the APK, agent, and loaded shim. **Any native Fatal signal anywhere in Android failed the iteration**, including background processes. Crash logs were read without clearing them. Each iteration stopped its owned server/probe and removed its serial's forwards.

These results apply to the stated fixture/image/version pair, not every APK, Magisk module, or ROM. AOSP and other APIs were not rerun in this Google Play-focused matrix.

## Build, UI, and data

**157 Swift tests** (141 Core, 16 feature) and **three Python tests** passed. JavaScriptCore coverage includes lock order, idempotence, enable/deoptimize/flag-read errors, failed suspension, lock release, native API restoration, reentry rejection, and unverified version/interface/layout rejection. Both bundled templates ran in the harness. [Swift log](regression-evidence/frida-api32-deopt-2026-12-11/swift-tests.log), [Python log](regression-evidence/frida-api32-deopt-2026-12-11/python-tests.log).

0.10.4 added Google Play API 32 selection for Frida 17.31.1 while retaining 16.7.19. The template matches the selected version. Zygisk-disable/cold-restart rules from 0.10.3 remain. Global Python/npm clients were unchanged. Bundled shim hashes matched source; `codesign --verify --strict` passed. [Build metadata](regression-evidence/frida-api32-deopt-2026-12-11/build.json), [build log](regression-evidence/frida-api32-deopt-2026-12-11/release-build.log).

At that milestone, `dist/MandroidE.app` was promoted to 0.10.4 by rename after verification; 0.10.3 was preserved at `dist/MandroidE-before-deoptimization-20261211.app`. The running executable was not overwritten. No app launch or deleted AVD recreation was performed during promotion. [Promotion evidence](regression-evidence/frida-api32-deopt-2026-12-11/promotion.json).

A separate Frida 16.7.19 regression passed one cold boot, five spawns, two reattachments, and 21 callbacks without native crashes. These are excluded from Frida 17 totals. [Legacy summary](regression-evidence/frida-api32-deopt-2026-12-11/legacy-regression/summary.json).

The initial empty UI library followed the user's deliberate deletion of the test device after both matrices. No deleted profile, AVD, or userdata was recreated. A new canary root containing only a profile and marker, with no userdata, was then used for UI checks. Startup and **17.31.1 → 16.7.19 → 17.31.1** preserved both files. Copy buttons showed success notices for both versions, but clipboard contents were not read back. The UI executable matched the candidate after stripping signatures on a copy; resources matched byte-for-byte. **The server/VM UI journey was not repeated.** [UI scope](regression-evidence/frida-api32-deopt-2026-12-11/ui-verification.json).

All **542/542 original user-library files** retained SHA-256, size, and mtime, with none added or lost. Two test apps were stopped by owned PID, and no test emulator/forward remained. Canary data and evidence were retained. Cleanup explicitly records the user-deleted AVD without requesting restoration; initial observations remain for audit. [Preservation](regression-evidence/frida-api32-deopt-2026-12-11/preservation.json), [cleanup](regression-evidence/frida-api32-deopt-2026-12-11/cleanup.json). Private file paths/hashes remain outside Git in `.research`.

## Reproduce

Use a separate disposable library with exactly one Regression Google Play API 32 profile and `.regression-root` containing `disposable`. Grant Magisk Shell access, explicitly disable Zygisk, and cold-restart the test VM. Build with `bash scripts/build-frida-smoke.sh`; the agent pins bridge 7.1.0. The Frida 17 venv must match server 17.31.1.

```bash
python3 scripts/test-frida-cold-start.py \
  --root /absolute/disposable/root --id TEST_DEVICE_UUID \
  --probe /absolute/path/to/MandroidEProbe \
  --version 17.31.1 --client-python .research/frida-venv/bin/python \
  --agent .research/frida-smoke/agent.js --require-suspend-all \
  --iterations 10 --spawn-cycles 5 --deopt-stress \
  --out-dir .research/frida17-cold-results
```

Omit `--deopt-stress` for normal journeys. Test writableSystem off/on separately while the VM is stopped, preserving userdata and restoring the profile afterward. Never share a data root between two drivers/apps. `--compat-script` selects a control shim without modifying product resources. The driver stops on failure with a nonzero exit. Retain failed attempts as evidence.
