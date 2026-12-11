# Display improvements — 2026-12-09

Release: MandroidE 0.7.0, macOS Apple Silicon. Final signed app: `dist/MandroidE.app`.

## 1. Separate display

Verified through the macOS UI on a disposable Android 15 AOSP AVD:
- Detach during boot, close the detached window, and return to the main view.
- Detach again with live video; the same video view and stream continue rendering.
- Open the tools sheet from the detached window; the main window comes forward.
- Select native Android Emulator mode before boot. The launched process is
  `qemu-system-aarch64` without `-no-window`. Emulator logs confirm a native window
  and a completed boot. No scrcpy server process or ADB video forward exists.

## 2. Default FLAG_SECURE override

Old profile decoding and the UI default enable the override preference. The
integrated app reported the override active only after verifying root UID 0 and
receiving the agent readiness message. A stopped session does not download or
activate the helper.

The fixture in `android/` always sets FLAG_SECURE and draws a known green canvas.
On an isolated API 35 AOSP AVD, screenshots contained:

| State | Green fixture pixels | Black pixels |
|---|---:|---:|
| Original policy | 0 | 917,972 |
| Temporary override active | 800,140 | 0 |
| Injector stopped, activity reopened | 0 | 917,963 |

Recheck the captured fixture PNGs with:
`python3 Tests/DisplaySmoke/verify_capture.py .research/display-smoke`.
The Google Play billing/authentication screen was not used for these tests.
Live capture verification in this change covers API 35 ARM64, not every supported
Android image or the Intel emulator. Changing the setting requires a new boot
and new surfaces. Existing device policy restrictions retain the original result.

## 3. Buttons and hover titles

Verified live embedded/detached Home and Recents controls, immediate hover text,
tools from the secondary window, and opening/cancelling APK and screenshot file
dialogs in native mode. Disabled controls expose a reason through their help text.
Native mode correctly disables the embedded clipboard control and explains use
of Command-V directly in the Emulator window.

The revised rotation action changed `mUserRotation` to `ROTATION_90` while keeping
`USER_ROTATION_FREE`. A portrait-only launcher kept its portrait layout, as
expected; the tooltip now explains that the foreground app must support rotation.

## 4. Performance and regression checks

- Balanced streaming confirmed at 720 × 1280 for a 1080 × 1920 AVD; previous
  maximum was 1080 × 1920. Balanced bitrate cap changes from 8 to 4 Mbps.
- Low-power and sharp presets remain available. Limits are caps, not measured FPS.
- Decoder backpressure tests verify that decoding resumes at a keyframe after
  overload rather than accepting dependent frames from a broken sequence.
- Native mode omits the encoding, video transport and decoding path entirely.
- 63 Swift tests in 10 suites passed. Release build and `codesign --verify --strict`
  passed. No benchmark percentage is claimed.

## Primary references

- [Android FLAG_SECURE](https://developer.android.com/security/fraud-prevention/activities)
- [Android Emulator launch options](https://developer.android.com/studio/run/emulator-commandline)
- [AOSP Android 12 WindowState](https://github.com/aosp-mirror/platform_frameworks_base/blob/android-12.0.0_r1/services/core/java/com/android/server/wm/WindowState.java)
- [scrcpy device rotation implementation](https://github.com/Genymobile/scrcpy/blob/v5.0.1/server/src/main/java/com/genymobile/scrcpy/device/Device.java)
- [Frida injector 16.7.19](https://github.com/frida/frida-core/tree/16.7.19/inject)
