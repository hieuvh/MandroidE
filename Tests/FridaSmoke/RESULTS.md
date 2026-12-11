# Android 12 Frida Results — 2026-12-09

Historical device: Android 12 Google Play ARM64 API 31, build `SE1A.220203.002.A1/8151367`, AVD `mandroide_a9479dec24b34a88b397933e56ab791f`, Magisk 26.4. Apple Silicon with Hypervisor.Framework. MandroidE's `FridaSession` verified a UID 0 server on a private guest loopback port accessed through ADB forwarding.

The only instrumentation target was project fixture `app.mandroide.fridaprobe`, whose source is in this directory.

## Spawn and attach

**Frida 16.7.19 passed.** Suspended PID **5387** accepted an ARM64 agent/script, resumed, and emitted three Activity Java calls. Success was not reported before resume.

After hook removal/unload/detach, the Activity continued. Three reattachments retained **PID 5387**, checked `original:control`, received three freshly tokened callbacks, and removed hooks successfully. A separate `--fresh-attach` run opened an Activity through Activity Manager with a different PID and passed native attach/Java hooks. [Fresh-attach JSON](results/result-frida16-fresh.json).

## Java hook

The verified pair was **16.7.19**, frida-tools **13.7.1**, with `Java.deoptimizeEverything()` before hook installation. The same-PID run produced **12 callbacks**, three on spawn and nine on reloads. Each established:

1. Original return `original:<token>:<counter>`.
2. Hooked return `hooked:<token>:<counter>`.
3. The Activity logged the replaced value it received.
4. After removal, the Activity logged original values again.

The agent clears `.implementation` before unload. Deoptimization is process-local and can reduce performance. [Full same-PID JSON](results/result-frida16-final.json) includes state/PID/token/callback/UTC time; those timestamps correspond to December 9 in Vietnam.

## Failures and handling

| Configuration | Observation | Project response |
|---|---|---|
| 16.7.19, no deoptimization | First hook worked; reload SIGSEGV in ART | Use deoptimization and retain restoration checks |
| 16.7.19 with deoptimization | Spawn/fresh attach/three reloads passed | Add version selection, template, and rerun scripts |
| 17.31.1 raw Python `create_script()` | `typeof Java` was `undefined` | Explicitly bundle the [Java bridge](https://frida.re/docs/bridges/) |
| 17.31.1 + bridge 7.1.0 | Spawn/new-PID attach passed; reload SIGSEGV | Retain [fresh-attach evidence](results/result-fresh-attach.json); use 16.7.19 for API 31 reloads |
| 17.31.1 + bridge 7.0.13 | Reload still crashed | Do not claim downgrade as a fix |
| 17.31.1 + bridge 7.1.0 + deoptimization | Spawn ART abort: `unexpected non-runtime method without instrumentation exit return or interpreter frame` | Do not apply this API 31 Frida 16 pattern to that Frida 17 pair |
| Automated CLI without interactive stdin | Some tools returned `file descriptor cannot be a negative integer (-42)` | Build via Compiler API/test through Python; interactive CLI requires a TTY |

This milestone did not fix upstream Frida 17. Version 0.5.1 supplied fixture-specific compatibility, not universal APK/version support. Other bridges, Android 12L, multi-class-loader apps, and native hooks were outside this run. Later API 32 fixes are documented separately.

All **41 Swift tests / eight suites**, release build, and ad-hoc signature verification passed. APK/Python/npm test tools remained outside the macOS bundle.
