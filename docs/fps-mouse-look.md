# FPS Mouse Capture and Camera Controls

Behavior described through 0.10.1.

## Usage

1. Use the embedded or detached MandroidE display. Enable game mapping with the gamepad button or **F8 / Fn-F8**.
2. Select **Arrange**. Position **CAM** over the camera region, **FIRE** over the fire button, and **AIM** over the aim button. Select **Done**.
3. Press the crosshair button or **F9 / Fn-F9** to capture the mouse. Relative movement controls the camera. Left/right mouse buttons hold fire/aim independently of WASD and Space/E/Q/R/F.
4. **Escape or F9** releases all touches, shows the cursor, and returns control to macOS. Escape while captured does not send Back to Android. A subsequent Escape after release retains normal Back behavior.

Aim may be held or toggled by the game. Valu uses a toggle: right-click once to aim and again to exit. Releasing a touch does not clear an aim state already toggled inside the game.

**Controls → FPS Mouse** provides sensitivity 0.1–5×, invert Y, camera position, radius 5–40% of the shorter edge, fire/aim positions, and right-click enablement. Sensitivity is normalized to Android's shorter edge: at 720 pixels, 1× means one pixel per mouse delta unit. macOS may accelerate NSEvent deltas; this is not raw device input.

Capture never activates automatically on boot, reconnect, or app launch. Absolute touch, Option-drag, trackpad multitouch, and scrolling pause while captured. Menus/tools, app switching, focus loss, minimization, resizing, display changes, or stream shutdown release capture and held touches. The native Android Emulator window does not use this mode.

## Implementation

Core Graphics decouples mouse movement from cursor position. The pointer is centered in Android and hidden with balanced hide/show calls. NSView receives mouseMoved and drag deltas. No event tap, global keyboard capture, or Input Monitoring permission is used.

Since 0.10.1, zero-delta events with changed positions use AppKit coordinate differences as a fallback. Native deltas take priority and are not added to coordinate differences. The baseline is cleared on release and reset to center on capture to avoid using a previous session's position.

The camera uses its own finger ID, separate from WASD, fire, aim, and action keys. Fractional motion accumulates. At the camera-region edge, the controller sends UP and DOWN at center, then continues in the same direction; it does not drag back across the region. Invalid deltas are discarded and extreme deltas are bounded to prevent unlimited packet queues. The ten-finger limit remains enforced.

FPS settings are stored in profiles and archive format 3. Version 0.9 profiles/format 2 retain mappings and receive FPS defaults. Version 0.10 onward reads formats 1/2/3; 0.9 rejects format 3.

## Verification

`FPSInputTests` covers relative/fractional deltas, resolution scaling, invert Y, camera recentering, independent WASD/fire/aim, release, finger/packet limits, NaN/infinity, and 0.9 migration. `DeviceArchiveTests` covers FPS backup/restore/clone and older archives.

0.10.0 passed **113 tests in 15 suites**, including real QCOW and ensuring repeated keys cannot reacquire touches after Escape/focus loss. Regression testing also found a child could retain a data lock briefly before exec; the owner now explicitly unlocks flock before close. [0.10.0 log](fps-evidence/full-tests.log).

0.10.1 passed **116 tests in 15 suites**, including absolute-position fallback, native-delta priority, and baseline reset. Valu testing covered WASD, horizontal/vertical/sustained camera motion, fire, aim toggling, combined controls, and Escape. See the [game report](fps-game-testing.md) and [0.10.1 log](fps-game-evidence/full-tests.log).

A MotionEvent fixture ran on separate AOSP API 35 ARM64 devices at 720 × 1280 and 1280 × 720. It received camera + WASD + fire + aim simultaneously with ≤ 2 px error. Camera recentering retained the other three fingers. Release and stream shutdown ended at active = 0. Evidence: [result](fps-evidence/result.json), [log](fps-evidence/probe.log), [portrait](fps-evidence/portrait-touch.json), [landscape](fps-evidence/landscape-touch.json). These checks do not establish performance, latency, or commercial-game compatibility.

In the 0.10.0 UI check, F9 changed the button to Release FPS Mouse and showed capture state. Escape released capture while the fixture Activity remained open. Left-click delivered DOWN/UP. UI automation timed out before a second F9/focus-loss check; process sampling showed the main thread still running its event loop. Synthetic drags did not verify relative deltas in that build, and no physical mouse test was performed. [UI observations](fps-evidence/ui-result.json), [UI MotionEvents](fps-evidence/ui-touch.json).

References: [mouse/cursor association](https://developer.apple.com/documentation/coregraphics/cgassociatemouseandmousecursorposition(_:)), [cursor warping](https://developer.apple.com/documentation/coregraphics/cgwarpmousecursorposition(_:)), [Apple Game Porting Toolkit mouse guidance](https://github.com/apple/game-porting-toolkit/blob/main/game-porting-skills/skills/setting-up-macos-window/references/mouse-and-cursor.md).
