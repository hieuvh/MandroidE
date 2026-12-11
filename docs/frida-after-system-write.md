# Android 12 Google Play: Writable /system and Frida — 0.6.1

Historical check on **2026-12-09**, Android 12 Google Play API 31 ARM64 with Magisk 26.4. At that milestone, `writableSystem: true` was saved for device `A9479DEC-24B3-4A88-B397-933E56AB791F`, and MandroidE 0.6.1/server 16.7.19 remained running after testing. This describes that session, not a current process state.

## System writes

A root-created `/system/etc` probe was read through ordinary ADB, retained through both Frida journeys, then deleted and confirmed absent. OverlayFS stayed `rw`; su UID 0, ordinary ADB UID 2000, and SELinux Enforcing were preserved. The early-mount helper's recorded boot ID matched the current boot.

The private ext4 layer lived in userdata, without changing SDK images. A separate disable/reboot check removed the `mandroide-system-rw` mount while preserving backing for later reuse.

## Spawn, attach, and Java hooks

Both spawns passed, with historical PIDs 5780 and 6174. Frida spawned suspended, attached, loaded Java hooks, and resumed with writable `/system` active. Three same-PID reloads passed on 5780. A separately launched process, PID 6332, passed fresh attach independently of spawn PID 6174.

**18 real Java calls** passed: 12 across spawn plus three reloads, and six across spawn plus fresh attach. Each session verified three Activity-visible hooked return values. Original behavior returned after detach and the process continued.

```js
Java.perform(() => {
  Java.scheduleOnMainThread(() => {
    Java.deoptimizeEverything();
    // Add Java hooks here.
  });
});
```

Fixture `app.mandroide.fridaprobe`, client/server 16.7.19, frida-tools 13.7.1. These results do not guarantee other APKs or versions.

## Fixes

- Late OverlayFS mounting after zygote caused spawn timeouts on the tested API 31 configuration. A Magisk post-fs-data helper now mounts before zygote. The app synchronizes a userdata flag and reboots for helper/state changes.
- JavaScript-thread deoptimization aborted ART with this layer. Moving deoptimization and hook installation into `Java.scheduleOnMainThread()` passed the full journey; app/smoke templates were updated.
- Cleanup now targets the fixture even if spawn times out before returning a PID. `--attach-only` supports independent diagnosis.

Release build/signature checks and **58 unit tests in nine suites** passed.

## Evidence and reproduction

- [Combined summary](system-write-evidence/frida-with-system-summary.json)
- [Spawn + three reloads](system-write-evidence/frida-with-system-reattach.json)
- [Spawn + fresh-process attach](system-write-evidence/frida-with-system-fresh-attach.json)

Historical command, whose serial/port must be replaced with the current disposable session:

```bash
bash scripts/test-frida-android12.sh emulator-5582 64123 \
  --out docs/system-write-evidence/frida-with-system-reattach.json
```

Fresh attach adds `--fresh-attach --attach-cycles 1`. The wrapper defaults to `--deoptimize --main-thread --attach-cycles 3`. Obtain current forwarding values from MandroidE's Frida tools.
