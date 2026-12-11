# Game Controls and Hardware Configuration

Introduced in 0.9.0.

## Usage

Select **Embedded in MandroidE**, start the device, and enable the gamepad button. **F8 / Fn-F8** or **⌘⇧G** toggles mapping. Click Android to send keyboard input; turn mapping off before typing text. Detached displays use the same controller.

WASD holds one finger on a virtual joystick. Diagonal movement is normalized to a circle; opposite keys return the finger to center. Space, E, and Q default to independent touch buttons; R and F can be enabled. Press/hold/release maps to DOWN/MOVE/UP. macOS key repeats do not create extra fingers. Relative screen positions follow video resizing and rotation.

Select **Arrange**, drag WASD/buttons onto the game's controls, then select **Done**. Arrangement input is not forwarded to Android. Configuration also provides X/Y percentages, a 2–25% joystick radius relative to the shorter edge, per-button enablement, and overlay visibility.

The mouse is independent of keyboard touches. Hold **Option when starting a drag** for a second finger mirrored around the screen center. Enable **Trackpad Multitouch**, start with two fingers, and lift all fingers to finish. Trackpad positions map absolutely to Android; lifting one finger leaves the others held. macOS gestures may intercept events. Physical trackpad behavior remains unverified.

There are at most ten touch points with distinct IDs. MOVE/UP is never sent before DOWN. App/window focus loss, configuration changes, and window changes release all fingers. On stream shutdown, UP is queued after prior input, the TCP write side closes, and the receiver gets up to 500 ms before forced closure. A broken connection cannot guarantee Android receives UP.

## Hardware

HD Phone, Full HD Phone, Tablet, and Landscape Gaming presets set display, DPI, RAM, CPU, and storage together. Values remain individually editable, including width/height swapping. Ranges: RAM 1024–16384 MB, CPU 1–16, even display edges 320–3840 pixels, DPI 120–640, storage 6–128 GB. UI storage choices are 6/8/16/32/64/128 GB.

Hardware changes require a stopped device and no active operation. Storage changes are allowed only before first boot. Once userdata exists, presets retain its capacity; the AVD writer also checks actual disk configuration. Existing userdata is neither resized nor formatted. Sparse images may occupy less physical space than their capacity. Android reserves space for metadata/filesystems.

Older profiles default to 1080 × 1920, DPI 420, 6 GB, and game mapping off. Archive format 2 retains hardware and mappings, while format 1 remains readable. Version 0.8 rejects format 2. Later FPS format changes are documented in the [archive guide](device-archives.md).

## Verification

`GamingHardwareTests` covers diagonals/opposites/repeats, independent mouse/keyboard pointers, the ten-finger limit, rotation release, distinct scrcpy IDs, UP pressure, old profiles, validation, AVD settings, and storage locking. `DeviceArchiveTests` covers backup/restore/clone, replacement restore, and format 1.

A real Android journey on 2026-12-09 used a separate AOSP API 35 ARM64 AVD on Apple Silicon. `app.mandroide.gamingprobe` recorded MotionEvents without user accounts or existing AVD data.

| Check | Result |
|---|---|
| Portrait 720 × 1280, DPI 320 | Android and video dimensions matched |
| Same userdata, landscape 1280 × 720, DPI 240 | Booted with correct coordinates |
| 8 GB configured data disk | Android reported roughly 7.7 GiB after formatting |
| WASD + Space + two independent pointers | Four simultaneous points, coordinate error ≤ 2 px |
| Release keyboard while two mouse fingers remain | Exactly two points remained |
| Release final finger | POINTER_DOWN, POINTER_UP, final UP; active = 0 |
| Stop stream with three held points | All UP events received; active = 0 |

Evidence: [result](gaming-evidence/result.json), [log](gaming-evidence/probe.log), [portrait](gaming-evidence/portrait-touch.json), [landscape](gaming-evidence/landscape-touch.json). This verifies the input-handler-to-MotionEvent path, not physical trackpads, commercial games, FPS performance, or latency.

At this milestone, 103 Swift tests in 14 suites passed, including real qemu-img conversion: [test log](gaming-evidence/full-tests.log). Release 0.9.0 UI checks confirmed the gaming preset filled 1280 × 720, DPI 240, four CPUs, and 32 GB. Odd width 721 showed an error and disabled Create Device. The draft was cancelled and existing devices preserved. [Deployment evidence](gaming-evidence/deployment.json) records app hashes, the launched process, and a rollback copy.

With Android 15 AOSP and the Java/APK smoke toolchain installed:

```bash
bash scripts/build-gaming-smoke.sh
python3 scripts/test-gaming.py --probe .build/out/Products/Debug/MandroidEProbe --apk .research/gaming-smoke/apk/probe.apk
```

The script copies the probe into a test directory, reads the shared SDK, and creates private AVD/receipt data. Success clears test data while retaining logs/JSON. Failure retains diagnostic data.
