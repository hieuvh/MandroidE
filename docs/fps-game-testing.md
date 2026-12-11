# Android FPS Game Testing — 0.10.1

Tested on **2026-12-09–10** with Valu 1.0.0, Android 15 AOSP ARM64, 1280 × 720, DPI 240, 4 GB RAM, four CPUs, emulator 37.3.10. A separate AVD was used; no game installation or userdata changes affected the user's Google Play device.

## Results

| Action | Observation |
|---|---|
| W/A/S/D | Forward/left/back/right movement matched scene position/scale; release stopped movement |
| Horizontal camera | Captured mouse drags rotated the scene after the fix |
| Vertical camera | Downward drag looked down; horizon moved upward |
| Sustained camera drag | Rotation continued across camera-finger rebases |
| Left mouse | Holding fire reduced ammunition from 25 to 17 in the post-fix run |
| Right mouse | Toggled ADS; weapon centered/button lit, second click exited aim |
| Combined input | WASD worked while firing/aiming with camera touch active |
| Escape | Released capture, retained the match, and did not send Back |

[Structured result](fps-game-evidence/result.json), [post-fix vertical/fire video](fps-game-evidence/valu-fps-after-fix.mp4), [horizontal image](fps-game-evidence/valu-camera-horizontal-passed.png), [vertical/ammo image](fps-game-evidence/valu-vertical-passed.png), [movement/aim video](fps-game-evidence/valu-aim.mp4).

## Fix

Synthetic UI events had `NSEvent.deltaX/Y = 0` while `locationInWindow` changed. 0.10.0 read only deltas. `FPSMouseMotion` now falls back to coordinate differences only when both deltas are zero, preferring native deltas without double-counting. It clears the baseline on release and centers it on capture. [Native event log](fps-game-evidence/native-mouse.log).

Copy was revised from “hold right to aim” to a mapping description explaining game-dependent hold/toggle behavior. Valu's toggle is not a stuck-touch defect.

All **116 tests / 15 suites** passed, including absolute input, native-delta priority, and baseline reset. [Log](fps-game-evidence/full-tests.log). At this milestone, 0.10.1 (build 13) replaced the local app, passed signature checks, and reopened; 0.10.0 remained for rollback. [Deployment](fps-game-evidence/deployment.json).

## Reproduce

The unchanged APK came from [Valu's author release](https://github.com/daksh-mor/valu/releases/tag/v1.0.0), package `io.github.daksh_mor.valu`, SHA-256 `83e641639354336680c57ef50d3129f08e7487e56e8c8efb0ef2bf5eae070323`.

This game's Vulkan renderer failed presentation on the test device. The test used Godot's built-in OpenGL Compatibility option through the main Activity on rooted AOSP:

```bash
python3 Tests/FPSGameJourney/game_control.py start-valu
```

The helper requires `.fps-game-test-root`, one profile, and matching AVD identity. It launches/collects evidence; keyboard/mouse/menu actions pass through MandroidE UI.

Choose **Host Game → TDM → graybox → Start Match**, enable F8, and use **Arrange** to align the HUD:

| Control | X | Y |
|---|---:|---:|
| WASD | 0.18 | 0.78 |
| CAM | 0.65 | 0.45 |
| FIRE | 0.8944 | 0.8133 |
| AIM | 0.8193 | 0.5916 |

Joystick radius 0.1, camera region 0.18 of the shorter edge, sensitivity 1×, invert Y off. Press F9 before mouse testing and wait for scene feedback before Escape. [Configuration](fps-game-evidence/game-controls.json).

OpenArena 0.8.8.45 also ran but stalled loading a match in GLES1 `glGetFloatv` on Android 15/12 with emulator 37.3.10/36.2.12. GPU/GLAsyncSwap experiments did not resolve it. Unexecuted input steps were not marked passed, and experimental flags were not adopted.

## Scope

This is functional real-game testing with synthetic input. It does not establish physical mouse behavior, latency, stable FPS, commercial games, multiplayer, or four simultaneous in-game fingers. Separate MotionEvent fixtures cover four-touch behavior. The rooted OpenGL Valu configuration does not promise default compatibility on all Google Play devices.
