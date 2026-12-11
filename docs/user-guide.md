# MandroidE User Guide

Run commands from the repository root. Version notes describe historical milestones. Use the latest build and consult the [current support scope](../README.md#support-and-limitations).

## Launch and create a device

```bash
bash scripts/build-app.sh
open dist/MandroidE.app
```

1. Select **Add Device**, choose **Android 12 / 12L / 13 / 14 / 15**, and choose **Google Play** or **AOSP**. Each Android version/image type uses a separate device. Existing device data is never switched to another system image.
2. Choose a preset or expand **Customize Hardware** for RAM, CPU, and display settings. Enable **Set Up Root Automatically** if needed. Keep **Install Missing Runtime and Start Now** selected for the complete flow. The app asks for Google terms when the exact content has not previously been accepted; changed terms require review and acceptance.
3. The app downloads stable Android Emulator, ADB, and system images directly from Google. Installed Emulator/ADB packages are reused when metadata matches. Images coexist and are shared by compatible devices. Historical examples: the Android 12 Google Play ARM64 image was about **1.47 GB**, and the initial Android 15 runtime plan about **2.23 GB**. Allow at least **12 GB free for Google Play** or **8 GB for AOSP**. Android Studio, Java, SDK Manager, and Homebrew are unnecessary. CPU acceleration uses Hypervisor.Framework. The first embedded-display use additionally downloads scrcpy-server, about **734 KB**.
4. Select **Install APK** or drop an `.apk` into the tools area, then launch it from Android.
5. Use **ADB Shell**, screenshots, and **Back / Home / Recent Apps** when Android is ready.
6. On Google Play devices, open **Play Store** and sign in inside Android. The macOS app does not read your login credentials.

Multiple profiles have separate data and shared runtimes. **One device runs at a time.** Quitting MandroidE stops the emulator it started.

The four sections are **Overview**, **Configuration**, **Controls**, and **Tools**, selected with **⌘1…⌘4**. While Android runs, configuration/tools open beside the player. Backup, clone, and deletion also appear in the **•••** device menu. Management surfaces follow macOS light/dark appearance.

Development references: [architecture](architecture.md), [design system](design-system.md).

## Embedded Android display

Starting a device shows Android with a toolbar on the right. Click to tap, drag to swipe, and scroll to scroll. Right-click or Escape sends Back. Select the Android display before typing. **⌘V** pastes from macOS; **⌘C/⌘X** retrieves selected Android text. Unicode input uses Android clipboard injection. The Mac clipboard changes only after an explicit copy/cut action.

The toolbar provides Back, Home, Recent Apps, rotation, volume, paste, APK installation, screenshot, and root verification. **Android Tools** opens Play Store, ADB shell, root, Frida, and logs. RAM, CPU, and display settings are in **Configuration**. Use **Reconnect** to reconnect the display of the running device.

Embedded mode starts with `-no-window`. MandroidE downloads **scrcpy-server 5.0.1** from `Genymobile/scrcpy`, verifies its pinned SHA-256, and runs it through ADB shell. Two TCP connections via ADB forwarding carry H.264 video and control. `AVSampleBufferDisplayLayer` renders in NSView. No scrcpy desktop, SDL, FFmpeg, or Homebrew is needed. Audio remains with Android Emulator. Shutdown closes connections and removes only the session's own forwards and temporary server file.

### Detached display and performance

- **Detach Display** or **⌘⇧D** moves the same display into a separate window without rebooting. **Dock** or closing that window returns it to the main window. No extra VM or video stream is created.
- Before boot, choose **Configuration → Display → Android Emulator Window** for native Qt rendering. MandroidE does not run a video encoder/decoder or video forward in this mode. Navigation, volume, rotation, APK installation, and screenshots still use ADB. Paste with **⌘V directly in the emulator window**.
- Embedded video presets: **Efficient** (1024 px / 30 FPS / 2 Mbps), default **Balanced** (1280 px / 60 FPS / 4 Mbps), and **Sharp** (1920 px / 60 FPS / 8 Mbps). These are maximum long-edge dimensions and rate limits, not guaranteed frame rates.
- The server emits keyframes every second. On decoder overload, the player drops dependent frames until the next keyframe to avoid accumulating latency or rendering corruption. NAL scanning avoids copying the entire payload.
- Hover over icons for names, help, and status hints. Disabled actions explain readiness requirements. Navigation can use ADB while video is disconnected; clipboard needs a working control stream.

### FLAG_SECURE

**Disable FLAG_SECURE in This Device** defaults to selected for new and older profiles. It applies only after verifying **root UID 0** on the VM started by MandroidE. Without root, the UI reports FLAG_SECURE enabled and the device remains usable. With Magisk, grant Shell access and select **Verify Root**.

The helper downloads official `frida-inject 16.7.19`, verifies its pinned SHA-256 and ELF architecture, and temporarily handles WindowState's FLAG_SECURE bit. Other device-policy restrictions retain their original results. It does not modify APKs, system images, or authentication steps. Protected content, including payment/authentication screens, may appear in captures. To retain protection, disable this option before boot. Changing it requires a reboot to recreate surfaces. The disabled status appears only after the agent confirms execution.

For isolated UI testing, launch the binary with `--data-root /absolute/test/root`; that root owns its runtime, AVDs, and profiles.

Video preserves aspect ratio. Touch coordinates map to the image region, excluding letterboxing and updating on rotation. Dragging files from Android to the Mac is not supported.

### Game mapping and multitouch

- Toggle the **gamepad** button, **F8 / Fn-F8**, or **⌘⇧G**. Click Android to send keys. Mapping defaults off; turn it off before typing text.
- **WASD** holds/moves one joystick finger, including diagonals. **Space, E, Q** are independent touch buttons; **R, F** can be enabled. Holding a key holds its finger. Mouse touch remains independent.
- Select **Arrange**, drag WASD/buttons onto the game controls, then **Done**. **Controls → Key and Joystick Positions** provides X/Y, radius, and overlay visibility. Settings are per-device.
- **Option-drag** simulates two fingers mirrored around screen center. **Trackpad Multitouch** maps absolute finger positions: start with two fingers and lift all to end. macOS may intercept gestures. Physical trackpad testing remains outstanding.
- Up to **ten simultaneous touches** are supported. Focus loss, configuration changes, detach/dock, and stream shutdown release held points. These controls apply to embedded and detached MandroidE displays.

Android 15 fixture testing verified four simultaneous touches in portrait/landscape, accurate coordinates, and release on shutdown. It did not measure FPS/latency or commercial-game compatibility. [Hardware and input evidence](gaming-and-hardware.md).

### FPS mouse and camera

Enable mapping with F8, then use **F9 / Fn-F9** or the **crosshair** to capture/hide the pointer. Move to look, **left-click to fire**, and **right-click to aim**. Aim hold/toggle behavior depends on the game. **Escape or F9** releases capture and held buttons; captured Escape does not send Back. Focus loss, menus/tools, geometry changes, and disconnection also release capture. Capture state is not persisted across app launches.

**Controls → FPS Mouse** provides sensitivity **0.1–5×**, invert Y, camera region, fire/aim positions, and right-click enablement. Use **Arrange** to position **CAM, FIRE, AIM**; a clear area on the right is usually suitable for CAM. FPS uses relative movement and pauses trackpad multitouch/scrolling during capture. See [implementation and tests](fps-mouse-look.md).

0.10.1 added fallback for absolute mouse events with zero deltas. A separate Android 15 Valu fixture using compatibility OpenGL covered WASD, horizontal/vertical camera, fire/aim, and combined actions. [Game report](fps-game-testing.md). Physical mouse behavior and game performance were not measured.

### Hardware configuration

In **New Device** or **Configuration**, select HD Phone, Full HD Phone, Tablet, Landscape Gaming, or edit individual values. Select **Apply Configuration** to save; hardware applies on the next boot.

RAM is **1–16 GB** in 512 MB steps; CPU **1–16 cores**; each display edge **320–3840 even pixels**; DPI **120–640**. Storage choices are **6 / 8 / 16 / 32 / 64 / 128 GB**, editable only before first boot. Existing userdata retains its capacity; create another device to change it. Older profiles retain 1080 × 1920, DPI 420, and 6 GB. Maximum settings do not guarantee performance on every Mac.

## Root and writable system

Stock **Google Play** includes Play Store, Play Services, and Google Services Framework, but does not support direct `adb root`. Magisk provides root via `adb shell su` on the same device. **AOSP** uses `adb root` / `adb unroot`.

### Automatic root setup

Enable **Set Up Root Automatically** in **New Device**. The native flow provides the equivalent of `rootAVD.sh --create`: install the matching version/ABI, create a private AVD, boot stock, patch its ramdisk using official Magisk tools, reboot with the private patch, and verify UID 0. MandroidE neither calls that script directly nor modifies shared ramdisks. AOSP uses ADB root. Google Play selects **Magisk 26.4 for API 31–34**, **30.6 for API 35**; both APK sizes/SHA-256 values are pinned.

When Magisk prompts for **Shell**, select **Grant** inside Android. The display remains interactive during the wait; authorization is not bypassed. If the prompt expires, the device continues running with Magisk and **Verify Root** can be retried. Incomplete automatic root setup resumes on a later launch. Disabling **Boot with Magisk** also disables that profile's automatic-root request.

### Google Play with Magisk

1. Start a Google Play device with **Boot with Magisk** off.
2. Select **Install Magisk**. The app selects the compatible version, downloads from `topjohnwu/Magisk`, checks pinned SHA-256, creates a temporary boot image from that device's ramdisk, and invokes official `boot_patch.sh` inside Android. The device then reboots with its private patch.
3. Select **Verify Root**, granting Shell access if asked. Only `su -c 'id -u'` returning `0` enables **Root Shell** and shows `su · UID 0`. The app searches standard binary locations, including `/debug_ramdisk/magisk` on the tested API 35 ARM64 image.
4. To disable Magisk, stop the device, turn **Boot with Magisk** off, and restart. Stock Google Play ramdisk and the same app data are used.

Private patches live at `magisk/<device-uuid>/ramdisk.img` and are passed with `-ramdisk`. Receipts record stock/patched hashes, Magisk version, and architecture. Changed runtimes or patches are rejected until reinstalled. CPIO, gzip, and legacy LZ4 ramdisks are supported; gzip input retains gzip output.

If Package Manager cannot find the manager after first boot, the app reinstalls the official cached APK after hash verification. Existing manager data/grants are preserved. Missing/corrupt cache is never used.

Magisk su differs from root adbd: `adb shell id -u` remains `2000`, while the following must return `0` after approval. Substitute the current serial and correct binary path:

```bash
ADB="$HOME/Library/Application Support/MandroidE/sdk/platform-tools/adb"
"$ADB" -s emulator-5580 shell "/debug_ramdisk/magisk su -c 'id -u'"
"$ADB" -s emulator-5580 shell /debug_ramdisk/magisk su
```

The Magisk switch requires reboot and does not uninstall the manager. MandroidE does not install root-hiding modules or alter Play Integrity. Apps may independently reject rooted devices.

### AOSP and ADB root

Google Play startup verifies UID 2000 and packages `com.android.vending`, `com.google.android.gms`, and `com.google.android.gsf`. Magisk startup also checks its version; su verification is separate. Direct `adb root`/`unroot` is not called on Play images.

- AOSP's root switch targets the exact serial, then checks UID `0` or `2000`. An unknown result is not reported as enabled or disabled.
- The selected privilege is reapplied on every boot, including images starting with root adbd. Snapshots are disabled to avoid restoring stale privileges.
- ADB root applies to the guest shell. Android apps do not automatically get su/Magisk. macOS is not rooted, and no sudo is required.

### Writable /system

Since 0.6.1, Magisk post-fs-data mounts the private write layer **before zygote**. The app synchronizes a userdata enable flag and reboots when installing/upgrading the helper or changing state. The earlier 0.6.0 late mount caused spawn timeouts while attach still worked. Java deoptimization/hooks also moved to the main thread. Use 0.6.1 or later to manage this helper.

**Enable Writable /system** supports **Android 12 / 12L / 13 / 14 / 15**, Google Play with Magisk and AOSP. Select it while stopped, then start. The app prepares appropriate root and activates the layer. **Verify /system** creates, reads, and deletes a real probe and checks visibility through regular ADB outside the su namespace before reporting success.

On Google Play it enables automatic Magisk setup if necessary. Grant Shell access and verify UID 0. Use **Root Shell** for writes; production ADB remains UID 2000, so direct `adb push` to `/system` is not privileged. On AOSP use **ADB Shell** after UID 0 verification.

The private **OverlayFS** uses an ext4 image up to **512 MB** at `/data/adb/mandroide-system-rw/overlay-v1.img` in that guest's userdata. Metadata/journaling reduces usable capacity. Changes persist with the device and mount when enabled. Disable and reboot for stock contents; the layer remains available for later reuse. Deleting the device also removes the layer.

This overlays `/system`; SDK system images stay read-only. The app does not use production `adb remount`, temporary `-writable-system` copies, or disable AVB/verity/SELinux. Root is still needed for protected files. `/vendor`, `/product`, and `/apex` do not become writable through this option.

Real checks covered Android 12 Google Play/Magisk, Android 15 AOSP, and AOSP/Google Play API 32–34 in the [additional matrix](regression-api32-34.md). Configuration tests cover API 31–35. See [system-write verification](system-write-verification.md) and [Android 12 Frida verification](frida-after-system-write.md), which passed spawn, three same-PID reattachments, a fresh attach, and 18 Java calls. OverlayFS and filesystem tools must exist in the guest; otherwise the app reports an error.

General Terminal ADB usage, with the current app serial:

```bash
ADB="$HOME/Library/Application Support/MandroidE/sdk/platform-tools/adb"
"$ADB" -s emulator-5580 shell id -u
"$ADB" -s emulator-5580 logcat
```

## frida-server

Open **Frida** or **Android Tools**, enter the Mac client's version, then select **Install and Start frida-server**. **Detect Mac Client** reads `frida --version`. A blank field uses the detected client or latest release if no client is found. Explicit older versions such as `16.7.19` are supported.

The app selects the official `frida/frida` ARM64/x86_64 archive, checks size and SHA-256 when GitHub supplies it, extracts XZ with macOS libarchive, and validates ELF ABI before upload. The server must report the selected version and run as UID 0. Missing Magisk su authorization is requested first.

The official daemon listens on a **private Android loopback port**, with a separate free Mac port forwarded through ADB. **Copy Connection Command** produces a command such as `frida-ps -H 127.0.0.1:51234`. Install your own matching Mac client; MandroidE does not install global Python/Frida tools.

**Android 12 / API 31:** select **Use Frida 16.7.19 for Android 12** and **Copy Java Template**. The verified pair uses frida-tools 13.7.1, with `Java.deoptimizeEverything()` and hooks inside `Java.scheduleOnMainThread()` inside `Java.perform()`. Spawn, running-process attach, and three reloads on the same PID passed. Deoptimization may reduce performance. Frida 17.31.1 passed spawn/hook and fresh attach but still crashed ART during repeated reloads on the tested API 31 image, including with deoptimization.

**Android 12L / API 32 ARM64:** use client/server **17.31.1**, bridge **7.1.0**, and **Copy API 32 Java Template**. It validates ART layout/offset `0x150`, synchronizes deoptimization with SuspendAll/ResumeAll since **0.10.4**, then installs hooks on the main thread. Keep shim/hooks in **one agent**. Deoptimization may affect performance until process restart. **Google Play/Magisk requires Disable Zygisk and Reboot** before server startup; userdata remains and Zygisk modules stop functioning. **16.7.19** remains available with bundled Java. Templates match the selected version and reject unverified Frida versions. See [deoptimization](frida-api32-deoptimization.md), [offset verification](frida-api32-compatibility.md), and [cold-spawn history](frida-api32-cold-spawn.md).

The [Frida fixture](../Tests/FridaSmoke/README.md) checks three real Java calls per session, Activity-visible changes, and original behavior after detach. See [results/limits](../Tests/FridaSmoke/RESULTS.md). Frida 17's Python API requires a bundled `frida-java-bridge`; `Java` is not automatically available as in the CLI REPL.

Running status requires an open port and UID 0. Monitoring uses process birth time from `/proc/<pid>/stat` instead of repeatedly invoking su. **Stop Frida** terminates only the PID whose executable path matches this session's server, then clears its forward/temp directory. Quitting or stopping the VM also stops Frida. It does not autostart after reboot. An unrelated server on guest port 27042 is independent; use MandroidE's `-H` command. Attach/spawn compatibility still depends on Android, Frida, and the target app.

## Backup, restore, and clone

Stop the device and use **Backup and Clone**, its context menu, or **Device**:

- **Back Up Device…** creates `.mandroidebackup` containing configuration, apps, accounts, Android data, encryption keys, optional SD card, modem data, and private Magisk patch. The `/system` layer is in userdata. SDK, caches, snapshots, locks, and logs are excluded.
- **Clone Device…** creates a new name/UUID with independent storage and reassociated Magisk data. Android accounts and identities are copied; this does not create a new Android identity.
- **Restore Backup…** also works with an empty library. Preview and name a new device, or choose **Replace selected device data** when API/image type matches. Replacement requires explicit confirmation. Other devices and the source backup remain intact. Double-clicking a package opens the same preview.

Backups are unencrypted and contain account data; store them privately. QCOW2 disks are consolidated to independent sparse raw images, so logical sizes may exceed physical disk usage.

Restore requires matching CPU architecture and installed system-image revision/checksum. Historical runtimes are not downloaded automatically. Files pass size/SHA-256 checks while staging, then configuration/data/profiles commit through recoverable transactions. Cancellation or corrupt input before commit preserves existing devices. Existing backup packages are never overwritten. A crash during export may leave hidden `.UUID.mandroidebackup.partial`; complete packages appear only after publication.

Current exports use **format 3**, retaining hardware, key mapping, and FPS settings. Formats 1 and 2 remain readable; older apps reject unsupported newer formats. See the [archive design/tests](device-archives.md).

## Delete a device

Choose **Delete Device and Data…** in the device management/context menu and review confirmation. The app stops the selected device's Frida/display/emulator if running, then removes its AVD/configuration, apps/accounts/data, private Magisk receipt/ramdisk, and UUID-scoped logs. Shared runtimes/tools/caches remain. Deleting the last device leaves an empty library; no default profile is recreated.

Deletion journals the operation, moves private data to transaction originals, and saves the new list. A failure/crash before commit restores data and profiles on next launch. After commit, recovery only clears remaining originals. Transaction paths never follow symlinks.

## Data and runtime storage

Default application data:

```text
~/Library/Application Support/MandroidE/
├── sdk/                   # Emulator, ADB, system images
├── avd/                   # Per-device configuration and data
├── logs/                  # Emulator logs and shell launch scripts
├── magisk/                # Private patched ramdisks/receipts by UUID
├── tools/                 # Magisk, scrcpy-server, Frida caches
├── .downloads/            # Partial runtime downloads and resume metadata
├── .transactions/         # Commit journals and recovery originals
├── .staging/              # Temporary extraction/patch data
├── devices.json           # Device profiles
├── runtime-receipt.json   # AOSP runtime and accepted terms
├── runtime-receipt-google-play.json # API 35 Google Play runtime/terms
└── runtime-receipt-31-google_apis_playstore.json # Android 12 example
```

MandroidE does not read/change Android Studio AVDs or call `adb kill-server`. It uses the host's default ADB server, scopes device commands with `-s <serial>`, and manages only emulator processes it started.

Android 12/12L add `-feature -Vulkan` and disable **microphone input** (`hw.audioInput=no`). Older ARM images hung with microphone input on the tested Mac/current emulator combination. Audio output remains enabled; `-no-audio` is not added. Hypervisor.Framework acceleration remains active, and software graphics can be selected separately.

Installer selects the host ABI/stable channel, checks Google's sizes/checksums, extracts to staging, then commits complete packages. Emulator/ADB are shared. Installing Google Play retains AOSP images, profiles, and existing data. Stop the app's running VM before adding runtimes.

**Resume:** network failures retry up to three times with 1/2/4-second delays. Partial bytes survive exhaustion, Cancel, or process crashes. Select **Set Up Android** or restart device creation to resume. URL/size/checksum distinguish caches. Range/If-Range appends only validated remaining bytes; a full-file response restarts instead. Complete files still require checksums. Successful installation clears the plan's cache. Progress is weighted by package size and shows downloaded bytes.

**Recovery:** runtime installation, Magisk ramdisk storage, and deletion journal before replacing files. Startup rolls back uncommitted changes and retains committed results while clearing originals, before reading profiles/runtime state. Invalid journals or I/O failures preserve data, report paths, and block writes until resolved/reopened. One app instance owns each root. Old `.install-*`, `.magisk-install-*`, and `.delete-*` directories without journals remain for manual handling. Recovery repairs file transactions; it does not reconnect an old VM or guarantee disk-failure recovery.

See [recovery/download design and tests](crash-recovery-downloads.md).
