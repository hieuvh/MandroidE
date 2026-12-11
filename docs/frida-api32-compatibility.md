# Frida Java on API 32 ARM64 — 2026-12-11

**0.10.4 update:** the [Frida 17 deoptimization fix](frida-api32-deoptimization.md) adds SuspendAll/ResumeAll synchronization, separately from the [Zygisk/cold-spawn issue](frida-api32-cold-spawn.md). This report preserves 0.10.2 results. Use the latest report's instructions and scope.

The `Instrumentation::deoptimization_enabled_` offset was verified as **`0x150` / 336 bytes** on API 32 AOSP and Google Play. A layout-checking shim shipped in **0.10.2 (build 14)**. Four final configurations passed spawn, ten attach/hook/detach cycles on one PID, and three independent attachments: **56 hook sessions, 168 Java callbacks**. **148 Swift tests** passed. [Summary](regression-evidence/frida-api32-2026-12-11/summary.json).

The first Google Play spawn suffered a native failure and remains recorded as failed. Three subsequent fresh spawns, CLI runs, and three additional cold boots passed, without establishing that the initial crash was fixed. Release UI smoke was incomplete because computer use expired while selecting the isolated test app.

## Usage

On **Android 12L / API 32 ARM64**, select **Use Frida 17.31.1**, use a matching Mac client, and select **Copy API 32 Java Template**. Paste the entire template and add hooks at the marked location. The shim and hooks must be in **one agent**. Selection does not alter global Python/npm libraries.

Frida CLI provides `Java`. Frida 17 Python API users must bundle `import Java from 'frida-java-bridge'` with Frida Compiler. The verified versions were client/server **17.31.1**, bridge **7.1.0**, and CLI **frida-tools 14.13.2**. This template is not for API 31 or other architectures.

The template places `MandroidEApi32.install(Java)`, `Java.deoptimizeEverything()`, and hooks inside `Java.scheduleOnMainThread()`, called from `Java.perform()`. Deoptimization can slow the attached process and persist after unload/detach until process restart. Tests verify original Java behavior after detach, not restoration of ART optimization state.

## Cause and offset verification

Bridge 7.1.0's `_getArtInstrumentationSpec()` table stops at API 31. Its unmodified API 32 deoptimization returned `Unable to determine Instrumentation field offsets` on both images. Separate sequential negative controls: [AOSP](regression-evidence/frida-api32-2026-12-11/aosp-original-deopt-negative.json), [Google Play](regression-evidence/frida-api32-2026-12-11/play-original-deopt-negative.json).

The offset was not inferred from API 31. The test attached to the fixture and disassembled `art::Instrumentation::EnableDeoptimization` in `/apex/com.android.art/lib64/libart.so` through the first `ret`: 92 instructions on each image.

| Image | Function module offset | Flag read | Flag write |
|---|---|---|---|
| AOSP API 32 r2 | `0x53894c` | `0x5389ec: ldrb w8, [x22, #0x150]` | `0x5389f8: strb w8, [x22, #0x150]` |
| Google Play API 32 r4 | `0x538964` | `0x538a04: ldrb w8, [x22, #0x150]` | `0x538a10: strb w8, [x22, #0x150]` |

Both functions preserve the Instrumentation pointer with `mov x22, x0`. [AOSP disassembly](regression-evidence/frida-api32-2026-12-11/art-offset-aosp32.json), [Google Play disassembly](regression-evidence/frida-api32-2026-12-11/art-offset-play32.json). The raw payload's `api: "12"` is `Java.androidVersion`; ADB independently checked SDK 32 before each client run.

Field semantics were cross-checked with [Android 12L instrumentation.h](https://android.googlesource.com/platform/art/+/android-12.1.0_r1/runtime/instrumentation.h). The running binaries establish offset 336 here; C++ field offsets are not treated as a stable Android ABI.

## Shim boundaries

The [shim resource](../Sources/MandroidE/Resources/Frida/api32-compat.js) ships in the app and is used directly by the driver. It replaces only the current agent's `Java.deoptimizeEverything()` wrapper. Before installation it requires SDK 32, ARM64, eight-byte pointers, a matching native interface, function pointers in `libart.so`, byte-load/store instructions at offset 336 through an alias of `x0`, a return within the bounded scan, and a current flag of zero or one. Aliases are invalidated on register writes or native-call clobbers. Unknown layouts fail before API replacement.

The wrapper retains the bridge's original `withRunnableArtThread()`, VM, and lock path. Inside it, the flag is rechecked, native `EnableDeoptimization` runs if needed, then native `DeoptimizeEverything`. `finally` restores the native API even on exception. No ART object bytes or `libart.so` files are patched. The later 0.10.4 synchronization is described separately.

JavaScriptCore tests cover the bridge lock, idempotence, restoration after exceptions, per-call flag checks, other-runtime no-ops, and rejection of unknown layout/architecture/pointer/module/flag values. The Java template runs in a harness connecting the resource and initialization path. [Tests](../Tests/MandroidEFeatureTests/FridaAPI32Tests.swift).

## Runtime matrix

Two fresh AVDs used a separate data root on Apple Silicon, with no original userdata, accounts, or SDK. AOSP r2 used ADB root. Google Play r4 used Magisk **26.4**, adbd UID 2000, and su UID 0. Emulator **37.3.10.0**, platform-tools **37.0.3**. RuntimeInstaller downloaded images from Google and matched licenses to previously accepted content. [Revisions, URLs, checksums](regression-evidence/frida-api32-2026-12-11/runtime-packages.json).

| Configuration | Spawn + ten same-PID reattachments | Three fresh-process attachments | Verified callbacks |
|---|---|---|---:|
| AOSP, stock | [Passed](regression-evidence/frida-api32-2026-12-11/aosp-stock-cycles.json) | [Passed](regression-evidence/frida-api32-2026-12-11/aosp-stock-fresh.json) | 42 |
| Google Play, stock | [Passed after initial failure](regression-evidence/frida-api32-2026-12-11/play-stock-cycles-retry.json) | [Passed](regression-evidence/frida-api32-2026-12-11/play-stock-fresh.json) | 42 |
| AOSP, writable `/system` | [Passed](regression-evidence/frida-api32-2026-12-11/aosp-writable-cycles.json) | [Passed](regression-evidence/frida-api32-2026-12-11/aosp-writable-fresh.json) | 42 |
| Google Play, writable `/system` | [Passed](regression-evidence/frida-api32-2026-12-11/play-writable-cycles.json) | [Passed](regression-evidence/frida-api32-2026-12-11/play-writable-fresh.json) | 42 |

Every session checked baseline `original:control`, three tokened callbacks, original-call results, Activity-visible `hooked:<token>`, restored `original:<token>` in the same PID after detach, and shim offset 336. Server UID or RPC success alone was insufficient.

Each stock image also passed two extra fresh spawns. CLI loaded the packaged shim and received three callbacks on [AOSP](regression-evidence/frida-api32-2026-12-11/aosp-cli-template.log) and [Google Play](regression-evidence/frida-api32-2026-12-11/play-cli-template.log). Three additional Google Play cold boots passed spawn, hooks, and two reattachments each, ending with server exit zero, no forwards, and SELinux Enforcing. [Cold boots](regression-evidence/frida-api32-2026-12-11/cold-boots.json).

## Initial failure and limits

The [first Google Play spawn](regression-evidence/frida-api32-2026-12-11/play-stock-cycles.json) ended with `TransportError` before Java/shim events. Its [crash log](regression-evidence/frida-api32-2026-12-11/play-initial-native-crash.txt) showed SIGSEGV in Signal Catcher / `art::FaultManager::HandleFault`. There was no evidence assigning that failure to offset 336. The failed run is not counted as passed, and the shim was not claimed to fix it. Later runs did not reproduce it.

Only the stated ARM64 images, bridge, and version pair were verified. This is not a guarantee for every APK, ROM, Frida version, Intel, or ARM32. SELinux and USAP were not weakened to obtain results.

## Build and data

**134 Core + 14 feature tests** passed, including six new parameterized shim tests. [Swift log](regression-evidence/frida-api32-2026-12-11/swift-tests.log). Python drivers passed `py_compile`; the journey wrapper enabled the shim/deoptimization only for API 32 / 17.31.1.

At this milestone, the local app was promoted by rename to `dist/MandroidE.app`; its predecessor remained at `dist/MandroidE-before-frida32-20261211.app`. The running executable was not overwritten or the user's app stopped. Strict ad-hoc signature verification passed, Foundation located the resource, and its hash matched source. [Build](regression-evidence/frida-api32-2026-12-11/build.json), [log](regression-evidence/frida-api32-2026-12-11/release-build.log).

The new native UI smoke expired while selecting the app with a separate bundle ID/root. Copying through that UI and clipboard behavior were not marked passed. Resource/template tests and CLI checks passed independently.

All **542/542 original library files** retained hashes, sizes, and mtimes, with none added/lost. Test sessions stopped and ADB/forwards were empty. Test AVDs and the two newly downloaded images were removed only from their disposable root. Logs, JSON, SDK tools/licenses, and tool caches were kept. [Preservation](regression-evidence/frida-api32-2026-12-11/preservation.json), [cleanup](regression-evidence/frida-api32-2026-12-11/cleanup.json). Original-library paths/hashes remain private in `.research`.

## Reproduce

Prepare a rooted disposable API 32 AVD; complete Magisk/Shell setup on Google Play. Start server 17.31.1 and obtain the current serial/port from the app. Build the pinned bridge 7.1.0 fixture with `bash scripts/build-frida-smoke.sh`. Substitute your test session's values:

```bash
.research/frida-venv/bin/python scripts/test-frida-android12.py \
  --adb /absolute/disposable/sdk/platform-tools/adb \
  --serial emulator-NNNN --avd mandroide_UUID_WITHOUT_DASHES \
  --host 127.0.0.1:PORT --server-version 17.31.1 --api 32 \
  --api32-compat --deoptimize --main-thread --attach-cycles 10 \
  --out .research/frida-smoke/api32-cycles.json
```

Run separately with `--attach-only --fresh-attach --attach-cycles 3`. Keep the AVD ownership check. The driver installs/force-stops only `app.mandroide.fridaprobe`. Never pass the original library's root or serial.
