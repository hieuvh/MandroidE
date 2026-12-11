# Android Frida Smoke Tests

The [API 32–34 regression](../../docs/regression-api32-34.md) records AOSP/Google Play journeys and historical API 32 Java failures. `test-frida-android12.py` defaults to API 31 and accepts `--api 31…35`, `--avd` for ownership checks, and `--server-version` to verify the pair before installing the fixture.

Since 0.10.2, the [API 32 ART shim](../../docs/frida-api32-compatibility.md) passed spawn, ten same-PID reattachments, and three fresh attachments on AOSP/Google Play, stock/writable. Use 17.31.1, bridge 7.1.0, and `--api 32 --api32-compat --deoptimize --main-thread`. The driver uses the app's resource and requires verified layout/offset 336 each session. `test-regression-journey.py` selects this configuration for API 32/17.31.1. API 31 results below remain separate.

Since 0.10.4, [Frida 17 deoptimization](../../docs/frida-api32-deoptimization.md) adds SuspendAll/ResumeAll for 17.31.1/bridge 7.1.0. The template accepts only 17.31.1 or 16.7.19 before replacing the wrapper. `--require-suspend-all` requires runtime evidence. `--deopt-stress` starts and verifies two pure Java stack-changing workers before deoptimization, stopping them after each session.

Fixture `app.mandroide.fridaprobe` is built from this directory's Java source, requests no permissions, and has no network code. Its Activity calls `Probe.marker(String)` every 500 ms. The agent replaces `original:<token>` with `hooked:<token>`. Checks require hook events and Activity logs showing the received return value, not RPC calls alone.

## Spawn and attach

`device.spawn([package])` creates a suspended PID. The test attaches, loads the agent, resumes, and requires ARM64 plus three real Java calls. After unload/detach, the Activity stays alive for three same-PID reloads. Each checks original baseline, three new callbacks, and restored behavior. `--fresh-attach` launches another Activity normally through Activity Manager and checks a different PID.

## API 31 Java configuration

The complete **Android 12 Google Play ARM64 / API 31, Magisk 26.4** journey passed with:

- Client/server **16.7.19**, frida-tools **13.7.1**.
- `Java.deoptimizeEverything()` and hooks inside `Java.scheduleOnMainThread()`, called from `Java.perform()`.
- `.implementation` removal before unload and Activity-visible original behavior after detach.

Without deoptimization, the first hook worked but same-PID reload caused ART SIGSEGV on the tested image. Deoptimization affects only the attached process and can reduce performance. This is fixture-specific compatibility evidence.

17.31.1/bridge 7.1.0 passed spawn/hook and fresh attach but crashed on same-PID reload. Bridge 7.0.13 did not fix it; deoptimization with 17.31.1/7.1.0 aborted ART at spawn. Do not apply API 32 conclusions to API 31. [Results](RESULTS.md).

Frida 17 Python `create_script()` does not provide `Java`; import and bundle `frida-java-bridge`. CLI REPL includes it. See [official bridges documentation](https://frida.re/docs/bridges/). Frida 16 uses its included bridge without adding bridge 7.x.

## Reproduce API 31

Use an authorized test Android 12 device, verify UID 0, select **Use Frida 16.7.19 for Android 12**, and start the server. Obtain the current Mac forward from the connection command. Do not assume port 27042 or a historical serial.

```bash
python3 -m venv .research/frida16-venv
.research/frida16-venv/bin/python -m pip install -r Tests/FridaSmoke/requirements-frida16.txt
FRIDA_SMOKE_LEGACY_ONLY=1 bash scripts/build-frida-smoke.sh
```

Replace the example serial/port with your disposable session:

```bash
bash scripts/test-frida-android12.sh emulator-5580 52077
bash scripts/test-frida-android12.sh emulator-5580 52077 --fresh-attach --attach-cycles 1 --out .research/frida-smoke/result-fresh.json
```

Default output is `.research/frida-smoke/result.json`. Spawn/attach/hook/restoration/cleanup failures return nonzero. Cleanup force-stops only the fixture, retaining its APK for reruns. It does not delete the AVD, clear system logs, or inject into unrelated apps.

The app's **Copy Java Template** provides:

```js
Java.perform(() => {
  Java.scheduleOnMainThread(() => {
    Java.deoptimizeEverything();
    // Add your Java hooks here.
  });
});
```

## APK toolchain

Only the fixture requires JDK/Android build tools. The macOS app/runtime adds no such dependency. Scripts need no Gradle/Android Studio or global installation. Tools live in `.research/frida-smoke-toolchain`:

| Tool | Download source | Verified checksum |
|---|---|---|
| Android platform 31 | [Google platform-31_r01.zip](https://dl.google.com/android/repository/platform-31_r01.zip) | SHA1 `ca5bcaa565cb37e9d287051d6dd0e49a5426ec29` |
| Build tools 37.0.0 | [Google build-tools_r37_macosx.zip](https://dl.google.com/android/repository/build-tools_r37_macosx.zip) | SHA1 `eb080751b2b2028eb3604f571027d6f7b3c46321` |
| Temurin 21.0.13.1+2 ARM64 | [Adoptium release](https://github.com/adoptium/temurin21-binaries/releases/tag/jdk-21.0.13.1%2B2) | SHA256 `48067f2b7c958ed104a9d8a5749be7d25220b0a356b4d2d1bcfaab3e16ad0b14` |

Use `FRIDA_SMOKE_JAVA_HOME`, `FRIDA_SMOKE_ANDROID_JAR`, and `FRIDA_SMOKE_BUILD_TOOLS` for installed alternatives. The test signing key is private to `.research/frida-smoke/test-key.p12` and must not be published.

For Frida 17 comparisons, run `npm ci --prefix Tests/FridaSmoke/agent`, point `FRIDA_SMOKE_PYTHON` to a Frida 17 Compiler Python, and build without `FRIDA_SMOKE_LEGACY_ONLY`. The lock pins bridge 7.1.0. Compiler API avoids interactive CLI stdin behavior.

Since 0.6.1, [writable-system checks](../../docs/frida-after-system-write.md) mount before zygote and run Java work on the main thread. `--attach-only` isolates attach, and fixture cleanup still runs after spawn timeouts without a returned PID.

## Google Play API 32 cold starts

`scripts/test-frida-cold-start.py` requires a disposable library with `.regression-root` containing `disposable`, exactly one API 32 Google Play profile beginning `Regression `, and matching `--id`. It rejects the original MandroidE library and holds the data lock for the matrix. Prepare runtime/APK/agent and Magisk Shell approval in that guest. On ARM64 API 32 use **Disable Zygisk and Reboot**: Magisk 26.4 can default Zygisk on for emulators when the database key is absent.

```bash
python3 scripts/test-frida-cold-start.py \
  --root /absolute/disposable/root --id TEST_DEVICE_UUID \
  --client-python .research/frida16-venv/bin/python \
  --out-dir .research/cold-start-results --iterations 12 --spawn-cycles 5
```

Defaults are client/server **16.7.19** and `agent-legacy.js`. Override `--version`, `--client-python`, and `--agent` together for controls. Venv imports/versions are checked before boot. Output must not already exist. Each iteration requires a fresh boot ID, Enforcing, preserved userdata marker, successful spawn/hooks, and two same-PID reloads. Only the fixture is installed/force-stopped. Crash logs remain intact. **Any native Fatal signal, including background processes, fails the iteration.** Successful hooks alone do not prove guest stability.

For **17.31.1**, add `--version 17.31.1 --client-python .research/frida-venv/bin/python --agent .research/frida-smoke/agent.js --require-suspend-all`; add `--deopt-stress` for concurrent Java load. `--compat-script` defaults to the product shim but can select an external control. Results hash the loaded APK/agent/shim.

Recreate the modern venv with `python3 -m venv .research/frida-venv`, install `Tests/FridaSmoke/requirements-frida17.txt`, run `npm ci --prefix Tests/FridaSmoke/agent`, then `bash scripts/build-frida-smoke.sh` without legacy-only mode.

Each iteration stops its probe and checks owned-serial forwards without deleting AVD/userdata/SDK. Failure stops the matrix by default. `--continue-after-failure` is for controls and still returns failure overall. Do not continue after cleanup timeout. Lower-level `--diagnostics` records a passive timeline; `--process-snapshots` reads `/proc` and can affect spawn timing.
