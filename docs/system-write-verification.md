# Writable /system — MandroidE 0.6.0

Validation date: **2026-12-09**.

**0.6.1 update:** Android 12 Google Play subsequently mounted the layer before zygote and passed Frida spawn/attach/Java hooks with three same-PID reloads. See the [combined report](frida-after-system-write.md). Results below preserve 0.6.0 history.

## Scope

**Enable Writable /system** is configurable for Google Play/Magisk and AOSP on **API 31–35**. It requires UID 0 through Magisk su or root adbd. Configuration/root rules cover all ten API/flavor pairs.

| Real guest | Root | Mount/write/read/delete | Reboot persistence | Disabled option |
|---|---|---|---|---|
| Android 12 Google Play ARM64, API 31 | Magisk 26.4 su UID 0; adbd UID 2000 | Passed | Read `verified-31` | Marker hidden in stock system |
| Android 15 AOSP ARM64, API 35 | adbd UID 0 | Passed | Read `verified-35` | Marker hidden in stock system |

Android 15 used a separate test AVD with installed SDKs; deleted user profiles were not recreated. API 32/33/34 and Google Play API 35 real mounts were not tested in this run. Configuration coverage is not runtime evidence for those images.

[Results](system-write-evidence/results.json) and [logs](system-write-evidence/) record repeated activation twice per reboot check to ensure no stacked overlay or reformatted backing. Regular ADB readback after su creation established visibility beyond a private su namespace.

On the separate API 35 AVD, a comment was appended to `/system/etc/hosts`, verified, and restored byte-for-byte with `cmp`; a new `/system/etc` file was created/read/deleted. [File-operation log](system-write-evidence/api35-file-operations.log) records success and SELinux Enforcing. This overwrite test did not use the account-bearing Google Play device's hosts file.

On API 31, a newly launched fixture also saw the layer through `/proc/<pid>/root/system/<probe>` and ordinary ADB. [Namespace log](system-write-evidence/api31-app-namespace.log) records both and SELinux Enforcing. Test markers/prototype folders were cleared; feature backing remained with userdata.

## Mechanism

OverlayFS merges `/system` with a private 512 MB ext4 image at `/data/adb/mandroide-system-rw/overlay-v1.img`. Image permissions are 0600; management directories 0700. Only a new staging image is formatted and renamed. Existing backing is never reformatted. ext4 journaling and sync before stop support persistence.

Google Play uses `magisk su -M -c` for the global namespace; AOSP uses root adbd. No `adb remount`, `-writable-system`, or AVB/verity/SELinux disabling is used. Successful runs reported **Enforcing**.

The private image receives `vold_data_file`, which [AOSP kernel policy permits reading/writing](https://android.googlesource.com/platform/system/sepolicy/+/refs/tags/android-13.0.0_r83/public/kernel.te). This labels one image rather than changing global policy. API 35 I/O failures were traced to AVC `kernel -> adb_data_file:file read` and fixed by this label.

An ext4 loop image was chosen because Android 12 tmpfs lacked security xattrs, and the encrypted data directory could not serve as overlay upper. See kernel [OverlayFS xattr/d_type requirements](https://docs.kernel.org/filesystems/overlayfs.html).

## Lifecycle regression

**53 tests / nine suites** passed, covering Google Play's Magisk/automatic-root requirement and rejection of production ADB root; no SDK image copying on API 31–35; repeated activation without formatting; symlink/owner/foreign-overlay rejection; failed-format staging; cleanup of only owned mounts/probe tokens; regular-ADB verification before writable status; stop-state reset; and avoiding unnecessary adbd restarts when AOSP already has UID 0.

Shell tests use temporary directories with mocked mount/mkfs, without mounting/formatting macOS filesystems. Guest logs provide separate real-mount evidence.

## Limits and probes

Only root can change root-owned files. Capacity is at most 512 MB minus metadata/journal/free-userdata constraints; copy-up may copy whole files. Disabling/rebooting hides retained changes; reenabling reapplies them; deleting the AVD removes them. Separate `/vendor`, `/product`, `/apex`, and other policy restrictions remain unchanged. Missing OverlayFS, loop devices, mke2fs, or chcon causes an error. Apps/services may need restarting to read changed files.

After building, `MandroidEProbe system <runtime-root> <device-uuid>` enables/verifies a test marker. `system-stock` checks it is hidden without activation. `system-hold <runtime-root> <device-uuid> <stop-file>` retains the guest for ADB checks until the stop file is created. Use disposable data only.
