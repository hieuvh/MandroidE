# First-Spawn Crashes on Google Play API 32 — 2026-12-11

**0.10.4 update:** use the [Frida 17 deoptimization fix](frida-api32-deoptimization.md). This report records 0.10.3 history and its Frida 16.7.19 option. The Zygisk configuration remains relevant.

Frida 16.7.19 with Zygisk off passed **18 cold boots, 90 spawns, 36 reattachments, and 378 Java callbacks** without native crashes. UI verification added three spawns, two reattachments, and 15 callbacks. **155 Swift and three Python tests** passed. All **542 original library files** retained hashes, sizes, and mtimes. Frida 17 failures and a pre-fix timeout remain recorded separately.

0.10.3 (build 15) introduced **Disable Zygisk and Reboot** for Google Play API 32 ARM64, followed by Frida client/server 16.7.19 and the API 32 Java template. Frida 16 includes Java. The shim validates native layout before deoptimization; offset 336 / `0x150` is unchanged. This avoids the observed Zygisk/ART conflict without patching ART binaries or upstream Magisk.

## Investigation and controls

Earlier testing checked fixture hooks without auditing all Android crashes. The new audit found **eight native crashes across five of 12 pre-fix cold boots**, despite all 78 fixture spawns succeeding. Hook success alone did not establish Android stability. [Baseline audit](regression-evidence/frida-api32-coldspawn-2026-12-11/baseline-audit.json).

A typical signature was SIGSEGV in `art::FaultManager::HandleFault+68`, fault address `0xd`, during spawning/ART thread initialization, sometimes before the first Java event. Tombstones could retain Gboard or `<pre-initialized>` cmdlines inherited before specialization. `/proc` and UID observations supported that interpretation. After resume, the driver requires `pidof app.mandroide.fridaprobe` to match the Frida PID; an early cmdline alone does not establish a wrong-app spawn.

Controls used the same test AVD/userdata, fresh boot IDs, and no snapshots:

| Configuration | Observation |
|---|---|
| Magisk 26.4, no Frida | Same ART crash in one of three runs; Frida/shim were not required to reproduce |
| Stock ramdisk, no Magisk/Frida | Nine runs × 12 normal fixture launches, no observed native crashes |
| Magisk 30.6 | Fixture succeeded but ART crashes remained; not adopted |
| One vCPU | Fixture failed with ART crashes and EGL aborts; CPU change rejected |
| Official emulator 36.2.12 | Fixture succeeded but two native crashes remained; backend downgrade rejected |

Evidence: [no Frida](regression-evidence/frida-api32-coldspawn-2026-12-11/control-no-frida.json), [crash](regression-evidence/frida-api32-coldspawn-2026-12-11/control-no-frida-02-crash.txt), [stock](regression-evidence/frida-api32-coldspawn-2026-12-11/control-stock.json), [extended stock](regression-evidence/frida-api32-coldspawn-2026-12-11/control-stock-extended.json), [Magisk 30.6](regression-evidence/frida-api32-coldspawn-2026-12-11/magisk30-batch-01.json), [one CPU](regression-evidence/frida-api32-coldspawn-2026-12-11/cpu1-batch-01.json), [older emulator](regression-evidence/frida-api32-coldspawn-2026-12-11/emulator36-batch-01.json).

## Zygisk default and mitigation

In [Magisk 26.4 db.cpp](https://raw.githubusercontent.com/topjohnwu/Magisk/v26.4/native/src/core/db.cpp), `db_settings` derives the Zygisk default from `is_emulator()`. With no `zygisk` database key, the daemon can enable Zygisk on an emulator. **An absent key does not mean disabled.** Absence of a Zygisk name in `/proc/maps` is also insufficient.

The experiment explicitly set `zygisk=0`, retaining Magisk ramdisk 26.4, emulator 37.3.10, and existing test userdata, then cold-booted. [Trial](regression-evidence/frida-api32-coldspawn-2026-12-11/disable-zygisk-trial.txt). Controls narrowed this to a configuration-specific Zygisk/ART conflict; they did not identify an upstream instruction-level race for a Magisk patch.

In **Tools → Frida**, the action verifies root, stops the session's Frida server, changes only `zygisk=0`, stops the selected display/VM, and cold-boots the same profile. It rechecks root/configuration before reporting readiness. Profiles, userdata, APKs, grants, and modules are preserved. **Zygisk-dependent modules stop working** until Zygisk is reenabled in Magisk and the guest rebooted.

Opening the app or selecting a Frida version never changes Zygisk automatically. Before starting the server on affected guests, the app rejects absent/enabled/unrecognized settings and pending-restart state. External Zygisk changes require a cold restart. This rule does not apply to AOSP, other APIs, or Intel.

Source: [parser/configuration](../Sources/MandroidCore/Root/FridaAPI32Compatibility.swift), [VM lifecycle](../Sources/MandroidCore/Sessions/EmulatorSession.swift), [UI action](../Sources/MandroidE/Features/Tools/AppModel+Tools.swift). ART shim, USAP, SELinux, default CPU, and SDK source were unchanged.

## Separate Frida 17 deoptimization crash

With Zygisk off and Frida 17.31.1/bridge 7.1.0, six cold boots passed; the seventh failed on its fifth spawn with `cur_depth_ != num_frames_` in `Instrumentation::DeoptimizeEverything`. This differs from `FaultManager + 0xd`. Moving deoptimization to a Frida worker, directly or after a main-loop barrier, still aborted on the first cold boot. Neither experiment entered the app. [Main-thread summary](regression-evidence/frida-api32-coldspawn-2026-12-11/frida17-main/summary.json), [crash](regression-evidence/frida-api32-coldspawn-2026-12-11/frida17-main/crash.txt), [worker](regression-evidence/frida-api32-coldspawn-2026-12-11/zygisk-off-worker-stock/summary.json), [barrier](regression-evidence/frida-api32-coldspawn-2026-12-11/zygisk-off-barrier-stock/summary.json).

The historical Google Play configuration then used Frida 16.7.19, its bundled bridge, offset 336, and main-thread deoptimization. The app changes versions only when explicitly selected and does not install global clients. AOSP retained its previous 17.31.1 guidance. The subsequent 0.10.4 fix addresses Frida 17 separately.

## Cold-boot matrix

Each iteration required a fresh boot ID, SELinux Enforcing, preserved userdata marker, five fresh spawns with distinct PIDs, two reattachments to the same PID, three Java callbacks per hook, Activity-visible replacement results, and restored original behavior after detach. Any native Fatal signal across Android failed the iteration.

| Final matrix | Cold boots | Spawns | Reattachments | Java callbacks | Native crashes |
|---|---:|---:|---:|---:|---:|
| Stock system | 12 | 60 | 24 | 252 | 0 |
| Writable `/system` | 6 | 30 | 12 | 126 | 0 |
| **Total** | **18** | **90** | **36** | **378** | **0** |

[Overall summary](regression-evidence/frida-api32-coldspawn-2026-12-11/summary.json), [stock](regression-evidence/frida-api32-coldspawn-2026-12-11/stock/summary.json), [writable](regression-evidence/frida-api32-coldspawn-2026-12-11/writable/summary.json). Crash logs were not cleared. Each iteration stopped its owned probe and checked forward cleanup.

Environment: emulator 37.3.10, platform-tools 37.0.3, Magisk core 26.4, Google Play API 32 ARM64 r4, fingerprint `SE1B.240122.005/11418786`, ART build ID `2b417e2566f5eb686666666b6ee952ea`, client/server 16.7.19 with bundled Java. Manager APK 30.6 remained from an upgrade control, while ramdisk/core had returned to 26.4. The app retained Magisk 26.4 selection for API 32. [Runtime metadata](regression-evidence/frida-api32-coldspawn-2026-12-11/runtime-packages.json), [UI/Magisk metadata](regression-evidence/frida-api32-coldspawn-2026-12-11/ui-verification.json). Results apply only to this fixture/configuration.

## Verified cache startup

The fifth writable-system attempt stopped before spawn because GitHub lookup timed out despite a cached server. It remains a failure, not a passing iteration or fixture native crash. Explicit-version startup now validates receipt, version, ABI, SHA-256, and ELF header and reuses valid cache before a network lookup. Missing/corrupt cache still downloads/verifies an official release; latest-version requests still require the network. Tests cover tampering and invalid ABI/version/ELF/checksum. [Retained timeout](regression-evidence/frida-api32-coldspawn-2026-12-11/writable-network-failure/summary.json), [server log](regression-evidence/frida-api32-coldspawn-2026-12-11/writable-network-failure/server.log).

## Tests and reproduction

All 141 Core + 14 feature Swift tests passed. New tests distinguish an absent key from zero, reject malformed database responses, scope the platform, and run SQL against a fixture database to check idempotence and preservation of other settings/root grants. Three Python tests ensure background crashes cannot be hidden by successful hooks. [Swift log](regression-evidence/frida-api32-coldspawn-2026-12-11/swift-tests.log).

[test-frida-cold-start.py](../scripts/test-frida-cold-start.py) accepts only a marked disposable library with one Regression Google Play API 32 profile. It rejects the original library, holds its data lock, and checks venv/version before booting. The lower-level driver offers a passive timeline, `--spawn-cycles`, `--diagnostics`, and optional timing-affecting `/proc` reads. See [FridaSmoke reproduction](../Tests/FridaSmoke/README.md#google-play-api-32-cold-starts).

## UI, build, and preservation

The restart-required flag is set before SQL. If ADB loses the response after commit, Frida remains blocked until reboot. Startup never changes all profiles' settings or client/server versions.

A candidate app with separate bundle ID/root checked the guard by setting pending Zygisk configuration to 1 while the current boot had Zygisk off. The app blocked Frida and showed the correct instructions. The action then produced a new boot ID and key zero while other settings and all root grants matched the pre-test snapshot. Userdata marker, UID 0, SELinux Enforcing, and OverlayFS remained intact. This tested pending configuration, not a stability run with active Zygisk.

UI version/template selection showed success, and bundled resources matched source. The UI-started server passed three spawns, two reattachments, and 15 callbacks without native crashes. Stopping Frida removed only its server/forward while scrcpy and video continued. Stopping the VM removed all remaining forwards. [UI verification](regression-evidence/frida-api32-coldspawn-2026-12-11/ui-verification.json), [client result](regression-evidence/frida-api32-coldspawn-2026-12-11/ui-client.json), [final crash log](regression-evidence/frida-api32-coldspawn-2026-12-11/ui-final-crash.txt).

At this milestone, 0.10.3 (build 15) replaced `dist/MandroidE.app` by rename after matrix/UI validation. The previous app remained at `dist/MandroidE-before-coldspawn-20261211.app`. Strict ad-hoc verification and resource hashes passed. [Build](regression-evidence/frida-api32-coldspawn-2026-12-11/build.json), [log](regression-evidence/frida-api32-coldspawn-2026-12-11/release-build.log).

All **542/542 original library files** remained unchanged in hash, size, and mtime, with none added/lost. The original library was neither booted nor reconfigured. The test app/VM stopped and forwards were removed. Test AVD, userdata, SDK, and evidence were retained at that time. [Preservation](regression-evidence/frida-api32-coldspawn-2026-12-11/preservation.json), [cleanup](regression-evidence/frida-api32-coldspawn-2026-12-11/cleanup.json). Private paths/hashes stayed in `.research`.
