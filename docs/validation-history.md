# Validation History

These entries preserve development history before open-source preparation. Counts and deployment states apply only to their original runs. See the [changelog](../CHANGELOG.md), [Frida 17 report](frida-api32-deoptimization.md), and [English edition](english-edition.md) for later work. Raw logs retain the tested build's original language.

## Development checks

Building requires Swift 6 and a macOS SDK from Xcode or compatible Command Line Tools. Users of a built app do not need Android development tools.

```bash
bash scripts/test.sh --no-parallel
bash scripts/build-app.sh
```

The [2026-12-10 post-design regression](regression-2026-12-10.md) used new AVDs in private roots with JSON evidence for root, clipboard, capture, `/system`, Frida, games, and archives. Its report distinguishes actual runtime images from untested configurations.

The [API 32–34 matrix](regression-api32-34.md) added six AOSP/Google Play images and fixed ZIP64 extraction, loop-node waits, Android 13–14 capture, and narrow-inspector layout. 142 Swift tests, capture on six images, and game input on three APIs passed. **Frida Java failed on both API 32 images** at that stage. All 542 original files retained hash/size/mtime.

The [2026-12-11 API 32 fix](frida-api32-compatibility.md) added an ART-layout-checking shim and Frida 17.31.1 template. Four configurations produced 168 verified callbacks and restored original behavior after detach; 148 Swift tests passed. Earlier failures remain visible.

**0.10.3** [cold-spawn work](frida-api32-cold-spawn.md) explicitly disabled Zygisk, cold-restarted Google Play API 32, and verified Frida 16.7.19. Eighteen cold boots, 90 spawns, 36 reattachments, and 378 callbacks passed without native crashes; UI added 15 callbacks. 155 Swift tests passed; 542 original files stayed unchanged. Explicit-version startup validates cached pins before avoiding network lookup.

**0.10.4** [Frida 17 synchronization](frida-api32-deoptimization.md) passed 20 cold boots, 100 spawns, 40 reattachments, and 420 callbacks without native crashes. 157 Swift + three Python tests passed; 542 files were unchanged. The local app was promoted with a 0.10.3 rollback copy. The user then deliberately deleted the test AVD; it was not recreated. A canary root checked UI version/copy notices, without repeating server/VM UI execution.

Core fixtures cover reduced official metadata, stable/ABI selection, extra Google Play ARM64 licenses, URLs/checksums, AVD configuration, old AOSP profiles, preservation during added runtime installs, failed-commit rollback, shell escaping, process timeout/cancellation, and controlled fake ADB/emulator root transitions. Google Play checks require all three Google packages and reject direct ADB root/missing services. Lifecycle tests need localhost sockets and may require a normal terminal outside a restrictive sandbox.

Unit fixtures do not replace real journeys. Google Play end-to-end checks should install through UI, verify packages, open the store, and use only authorized test accounts. AOSP should verify UID 0 and UID 2000. Both should install matching APKs, capture, restart, and confirm persistence.

## Earlier runtime milestones

**2026-12-08:** Apple Silicon UI installed API 35 Google Play ARM64 revision 9, booted with Hypervisor.Framework, verified UID 2000 and all Google packages, opened the store login screen, and saved a screenshot. Existing AOSP/root profiles remained. No Google login/download through a user account occurred in that run. All 19 automated tests passed.

**0.3, 2026-12-09:** Magisk 30.6 patched a private ramdisk for the existing Google Play device. Ordinary ADB returned 2000, `/debug_ramdisk/magisk su -c 'id -u'` returned zero, and version code was 30600. Store/services/framework/manager packages were present. Stock-ramdisk hash matched its pre-patch receipt. All 26 tests passed, covering CPIO merge, malformed boot images, per-device ramdisks, denied su, and invalid APK cache. Reopening the release and rebooting preserved granted root; Play Store still opened.

**0.4:** Embedded H.264 displayed 1080 × 1920 on the same Magisk Google Play device. UI clicks/drags, keyboard input, and Unicode paste into Settings worked. Native console rotation produced 1920 × 1080 while touch/text stayed accurate, then returned to portrait. Reopening/rebooting reverified UID 0. Process inspection showed headless `-no-window`; exit cleared forwards. All 32 tests passed, covering video headers/limits, letterboxing/rotation, and UTF-8. FPS/latency, audio, Intel, and continuous Vietnamese IME input remained unverified.

**0.5:** UI created API 31 Google Play ARM64 revision 9 while reusing Emulator/ADB and accepted terms. Automatic Magisk 26.4 setup verified code 26400 and UID 0. The user signed in inside that device; existing API 35 devices remained. Boot hangs were narrowed to older-image Vulkan/microphone input on this Mac. Compatibility settings retained audio output; stock boot took 12–16 seconds. Audible output was not tested.

Frida 17.31.1 on API 35 ran UID 0, connected with a matching client, and listed 140 processes/22 apps. Stop/shutdown cleared forwards. All 41 tests passed, including API 31 metadata, migrations, exact license content, scoped deletion/last-device deletion, parent symlinks, Frida URL/ABI/checksum, XZ/gzip, and PID-reuse recognition. Deletion tests used temporary data.

On API 31, the final daemon used a private guest port distinct from 27042, PPID 1, and UID 0. `frida-ps -H` and API enumeration found 123 processes/20 apps including system_server. Monitoring retained the server. Stop removed only its PID/temp directory/forward while embedded video continued, avoiding an unrelated non-root server on 27042.

**0.5.1:** Fixture `app.mandroide.fridaprobe` with Frida 16.7.19/deoptimization passed spawn and three same-PID reloads at historical PID 5387. Twelve callbacks returned `hooked:<token>` and each detach restored `original:<token>`. A separately launched Activity also passed attach with another PID. See `Tests/FridaSmoke/results/`; these results do not generalize to all APKs or Frida versions.

## Platform references

- [Emulator command line](https://developer.android.com/studio/run/emulator-commandline)
- [Hypervisor acceleration](https://developer.android.com/studio/run/emulator-acceleration)
- [System images, Google Play, and root](https://developer.android.com/studio/run/managing-avds)
- [Emulator/Platform Tools metadata](https://dl.google.com/android/repository/repository2-3.xml)
- [AOSP image metadata](https://dl.google.com/android/repository/sys-img/android/sys-img2-3.xml)
- [Google Play image metadata](https://dl.google.com/android/repository/sys-img/google_apis_playstore/sys-img2-3.xml)
- [Magisk 30.6](https://github.com/topjohnwu/Magisk/releases/tag/v30.6), [26.4](https://github.com/topjohnwu/Magisk/releases/tag/v26.4)
- [Magisk boot patching](https://topjohnwu.github.io/Magisk/install.html)
- [rootAVD ramdisk/fake-boot reference](https://github.com/galihlasahido/rootAVD)
- [scrcpy 5.0.1](https://github.com/Genymobile/scrcpy/releases/tag/v5.0.1), [protocol](https://github.com/Genymobile/scrcpy/blob/v5.0.1/doc/develop.md)
- [Frida Android](https://frida.re/docs/android/), [releases](https://github.com/frida/frida/releases)
- [Emulator renderer troubleshooting](https://developer.android.com/studio/run/emulator-troubleshooting)
