import Foundation

/// Per-AVD writable /system without modifying the SDK image or disabling AVB.
/// A loop-mounted ext4 upper works on kernels where tmpfs has no security xattrs
/// and /data's fscrypt directories cannot be used directly as an overlay upper.
public struct SystemWritePlan: Sendable {
    public static let directory = "/data/adb/mandroide-system-rw"
    public static let image = directory + "/overlay-v1.img"
    public static let backing = "/dev/mandroide-system-rw"
    public static let source = "mandroide-system-rw"
    public let token: String
    public init(id: UUID = UUID()) { token = id.uuidString.lowercased() }
    public var probe: String { "/system/.mandroide-rw-check-" + token }
    public var cleanupProbe: String {
        let path = ShellQuoting.quote(probe)
        return "if [ ! -L \(path) ] && [ -f \(path) ] && [ \"$(cat \(path))\" = \(ShellQuoting.quote(token)) ]; then rm -f \(path); fi"
    }

    public var setupScript: String {
        let q = ShellQuoting.quote
        return """
        set -eu
        umask 077
        base=\(q(Self.directory))
        image=\(q(Self.image))
        backing=\(q(Self.backing))
        probe=\(q(probe))
        fresh="$base/overlay-new-\(token).img"
        mounted_here=0
        overlay_here=0
        committed=0
        fresh_created=0
        probe_created=0
        fail() { echo "MandroidE: $*" >&2; exit 1; }
        cleanup() {
          result=$?
          trap - EXIT
          if [ "$fresh_created" = 1 ]; then rm -f "$fresh"; fi
          if [ "$committed" = 0 ]; then
            if [ "$probe_created" = 1 ]; then rm -f "$probe"; fi
            if [ "$overlay_here" = 1 ]; then umount /system || true; fi
            if [ "$mounted_here" = 1 ]; then umount "$backing" || true; fi
          fi
          exit "$result"
        }
        trap cleanup EXIT
        [ "$(id -u)" = 0 ] || fail 'UID 0 is required.'
        grep -q '[[:space:]]overlay$' /proc/filesystems || fail 'The Android kernel does not support OverlayFS.'
        for item in /data/adb "$base" "$image" "$base/owner" "$backing"; do
          [ ! -L "$item" ] || fail "Refusing symlink: $item"
        done
        if [ -d "$base" ]; then
          [ -f "$base/owner" ] && [ "$(cat "$base/owner")" = 'MandroidE-system-rw-v1' ] || fail 'The backing folder is not owned by MandroidE.'
        else
          mkdir -p /data/adb
          mkdir "$base"
          printf '%s' 'MandroidE-system-rw-v1' > "$base/owner"
        fi
        chmod 0700 "$base"
        if [ ! -e "$image" ]; then
          command -v mke2fs >/dev/null || fail 'The Android image is missing mke2fs to create a private write layer.'
          [ ! -e "$fresh" ] && [ ! -L "$fresh" ] || fail 'The staging file already exists.'
          set -C
          : > "$fresh"
          set +C
          fresh_created=1
          truncate -s 512M "$fresh"
          mke2fs -q -F -t ext4 -m 0 "$fresh"
          mv "$fresh" "$image"
          fresh_created=0
        fi
        [ -f "$image" ] || fail 'Backing storage is not a regular image file.'
        chmod 0600 "$image"
        # Loop I/O runs in kernel's SELinux domain. AOSP explicitly allows
        # read/write of vold_data_file virtual disks; adb_data_file fails with
        # EIO on newer enforcing kernels. Relabel only our private disk image.
        chcon u:object_r:vold_data_file:s0 "$image"
        sync
        mkdir -p "$backing"
        backing_device=''
        overlay_present=0
        while read device point type options rest; do
          if [ "$point" = "$backing" ]; then
            [ "$type" = ext4 ] || fail 'The backing mount is in use by another filesystem.'
            [ "$(cat /sys/class/block/${device##*/}/loop/backing_file)" = "$image" ] || fail 'The loop device does not point to MandroidE backing storage.'
            backing_device="$device"
          fi
          if [ "$point" = /system ] && [ "$type" = overlay ]; then
            [ "$device" = '\(Self.source)' ] || fail '/system already has another overlay. Refusing to add a write layer to that mount.'
            case ",$options," in
              *,upperdir="$backing/upper",*) overlay_present=1 ;;
              *) fail 'The /system overlay does not belong to MandroidE backing storage.' ;;
            esac
          fi
        done < /proc/mounts
        if [ -z "$backing_device" ]; then
          [ "$overlay_present" = 0 ] || fail 'An overlay exists, but its backing storage could not be verified.'
          # Older guests may return a free loop number before ueventd creates
          # its block node. Retry that transient lookup, preserving the image.
          loop_attempt=0
          while :; do
            if mount_output="$(mount -t ext4 -o loop,noatime "$image" "$backing" 2>&1)"; then
              mounted_here=1
              break
            fi
            loop_attempt=$((loop_attempt + 1))
            case "$mount_output" in
              *"losetup: /dev/block/loop"*": No such file or directory"*)
                if [ "$loop_attempt" -lt 10 ]; then sleep 0.2; continue; fi ;;
            esac
            printf '%s\\n' "$mount_output" >&2
            exit 1
          done
        fi
        for item in "$backing/upper" "$backing/work"; do
          [ ! -L "$item" ] || fail "Refusing symlink: $item"
        done
        mkdir -p "$backing/upper" "$backing/work"
        chmod 0755 "$backing/upper"
        chown 0:0 "$backing/upper"
        chcon u:object_r:system_file:s0 "$backing/upper"
        if [ "$overlay_present" = 0 ]; then
          mount -t overlay '\(Self.source)' -o "lowerdir=/system,upperdir=$backing/upper,workdir=$backing/work,index=off" /system
          overlay_here=1
        fi
        [ ! -e "$probe" ] && [ ! -L "$probe" ] || fail 'The probe file already exists.'
        set -C
        exec 3> "$probe"
        set +C
        probe_created=1
        printf '%s' '\(token)' >&3
        exec 3>&-
        chmod 0644 "$probe"
        [ "$(cat "$probe")" = '\(token)' ] || fail 'Unable to read back the data just written.'
        committed=1
        echo MANDROID_SYSTEM_OVERLAY_READY
        """
    }
}
