# Backup, Restore, and Clone

Introduced in 0.8.0; archive format evolved in 0.9 and 0.10.

## Usage

Stop the device, then use **Backup and Clone**, the context menu, or the Device menu. **Restore Backup…** is available even with an empty library. Finder treats `.mandroidebackup` as a package; opening one shows a restore preview.

Backups include the profile, userdata/encryption-key/SD-card disks, `data`, `modem_simulator`, and any installed Magisk ramdisk. The `/system` OverlayFS layer lives inside userdata. SDKs, caches, snapshots, locks, logs, and Frida processes are excluded. Backups are unencrypted and contain Android accounts/data. New packages have owner-only permissions on filesystems supporting POSIX permissions.

Clone and restore-as-new generate a new UUID and AVD configuration. Android identities and accounts are copied; a new Android identity is not promised. Replacement restore requires the same API and image type plus separate UI confirmation. It keeps the target UUID and replaces that device's configuration, data, and Magisk state. Other devices and the backup are preserved.

## Independence and compatibility

Emulator `.qcow2` disks often reference raw backing images in the original AVD. Copying the overlay alone is insufficient. Export validates the backing chain stays within the AVD, rejects symlinks, cycles, external data files, and QCOW encryption, then runs `qemu-img convert -f qcow2 -O raw -S 4096`. The resulting raw image has no backing dependency. The emulator may create a fresh overlay when booting restored data.

Sparse raw files are copied in blocks, skipping all-zero blocks and truncating to the final size. No hard links to the source device are created. SD cards and encryption keys use the same process. AVD configuration/descriptors are regenerated for the final path, without old AVD or staging paths. Magisk receipts are verified against the ramdisk and stock runtime, then associated with the target UUID.

Restore requires the same ABI and installed system-image revision/archive checksum. Runtimes are excluded, and historical runtimes are not installed automatically. Limits are 10,000 host files, 128 GiB per file, 512 GiB total, and 64 MiB for a Magisk ramdisk.

| Export version | Format | Compatibility |
|---|---|---|
| 0.8 | 1 | Base profile and device data |
| 0.9 | 2 | Adds display dimensions, DPI, data capacity, and game mapping. Reads formats 1/2; format 1 defaults to 1080 × 1920, DPI 420, 6 GB, mapping off. Version 0.8 rejects format 2. |
| 0.10 onward | 3 | Adds FPS camera/fire/aim, sensitivity, and axis inversion. Reads formats 1/2/3; older formats get default FPS values while retaining existing mappings. Version 0.9 rejects format 3. |

Pointer capture is macOS session state. It is neither backed up nor activated automatically after restore. The English edition keeps these format and schema values unchanged.

## Integrity, cancellation, and crashes

The manifest records format, timestamp, profile, ABI, system-image metadata, Magisk receipt, and each file's size/SHA-256. Preview reads a manifest limited to 4 MiB and validates structure. Restore hashes files while staging and rejects non-allowlisted paths, traversal, symlinks, special files, duplicates, and QCOW images disguised as raw. Only after full verification does a recoverable `FileTransaction` replace the AVD, descriptor, Magisk data, and `devices.json`.

An actor permits one archive operation at a time. The UI blocks launch/configuration and offers Cancel. The session must be stopped. Before backup, clone, or replacement restore, the service checks ADB and the AVD name to reject surviving emulators after an app crash. It does not stop unrelated emulators or call `adb kill-server`. Cancellation before commit clears staging and keeps the original device; after commit, the new result is effective.

Export writes to a hidden directory on the same volume and publishes by a no-overwrite rename. Existing packages remain intact; choose another name. A crash before publication can leave `.UUID.mandroidebackup.partial` for manual cleanup. Restore/clone uses private `.staging` data and journals to protect old data during commit.

## Verification

`DeviceArchiveTests` covers round trips, encryption keys/SD cards/host data, Magisk receipt UUID changes, clone independence after source deletion, replacement restore preserving other devices, corrupt checksums, traversal, symlinks, version/runtime mismatch, cancellation, and surviving emulators. Set `MANDROIDE_TEST_QEMU_IMG` to an installed runtime's qemu-img for real QCOW conversion coverage.

Run `bash scripts/test.sh --no-parallel` with localhost sockets allowed. With Android 15 AOSP installed on Apple Silicon:

```bash
python3 scripts/test-device-archives.py --probe .build/out/Products/Debug/MandroidEProbe
```

The script uses a separate root, reads the shared SDK, boots a new AOSP device, writes a random userdata marker, backs up, and clones. It deletes the source, then verifies the clone boots and reads the marker. It also boots a new restore, changes clone data, restores over it, and verifies the original marker after boot. Successful runs clear test data and retain logs/results; user accounts and existing AVDs are not used.

On 2026-12-09 this journey passed on API 35 AOSP ARM64 with Hypervisor.Framework and UID 0. Google Play/Magisk is covered by unit fixtures, not by this boot journey. Other APIs/ABIs are not established by that result.

Evidence: [JSON](device-archive-evidence/result.json), [probe log](device-archive-evidence/probe.log). References: [qemu-img convert](https://www.qemu.org/docs/master/tools/qemu-img.html#convert), [emulator files](https://developer.android.com/studio/run/emulator-commandline#understand-default).
