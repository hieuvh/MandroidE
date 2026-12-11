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
        [ "$(id -u)" = 0 ] || fail 'Cần quyền UID 0.'
        grep -q '[[:space:]]overlay$' /proc/filesystems || fail 'Kernel Android không hỗ trợ OverlayFS.'
        for item in /data/adb "$base" "$image" "$base/owner" "$backing"; do
          [ ! -L "$item" ] || fail "Từ chối symlink: $item"
        done
        if [ -d "$base" ]; then
          [ -f "$base/owner" ] && [ "$(cat "$base/owner")" = 'MandroidE-system-rw-v1' ] || fail 'Thư mục backing không thuộc MandroidE.'
        else
          mkdir -p /data/adb
          mkdir "$base"
          printf '%s' 'MandroidE-system-rw-v1' > "$base/owner"
        fi
        chmod 0700 "$base"
        if [ ! -e "$image" ]; then
          command -v mke2fs >/dev/null || fail 'Ảnh Android thiếu mke2fs để tạo lớp ghi riêng.'
          [ ! -e "$fresh" ] && [ ! -L "$fresh" ] || fail 'Tệp staging đã tồn tại.'
          set -C
          : > "$fresh"
          set +C
          fresh_created=1
          truncate -s 512M "$fresh"
          mke2fs -q -F -t ext4 -m 0 "$fresh"
          mv "$fresh" "$image"
          fresh_created=0
        fi
        [ -f "$image" ] || fail 'Backing không phải tệp ảnh thường.'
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
            [ "$type" = ext4 ] || fail 'Mount backing đang được sử dụng bởi filesystem khác.'
            [ "$(cat /sys/class/block/${device##*/}/loop/backing_file)" = "$image" ] || fail 'Loop device không trỏ tới backing của MandroidE.'
            backing_device="$device"
          fi
          if [ "$point" = /system ] && [ "$type" = overlay ]; then
            [ "$device" = '\(Self.source)' ] || fail '/system đã có overlay khác; không chồng lớp ghi lên mount đó.'
            case ",$options," in
              *,upperdir="$backing/upper",*) overlay_present=1 ;;
              *) fail 'Overlay /system không thuộc backing của MandroidE.' ;;
            esac
          fi
        done < /proc/mounts
        if [ -z "$backing_device" ]; then
          [ "$overlay_present" = 0 ] || fail 'Overlay tồn tại nhưng không xác minh được backing.'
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
          [ ! -L "$item" ] || fail "Từ chối symlink: $item"
        done
        mkdir -p "$backing/upper" "$backing/work"
        chmod 0755 "$backing/upper"
        chown 0:0 "$backing/upper"
        chcon u:object_r:system_file:s0 "$backing/upper"
        if [ "$overlay_present" = 0 ]; then
          mount -t overlay '\(Self.source)' -o "lowerdir=/system,upperdir=$backing/upper,workdir=$backing/work,index=off" /system
          overlay_here=1
        fi
        [ ! -e "$probe" ] && [ ! -L "$probe" ] || fail 'Tệp kiểm tra đã tồn tại.'
        set -C
        exec 3> "$probe"
        set +C
        probe_created=1
        printf '%s' '\(token)' >&3
        exec 3>&-
        chmod 0644 "$probe"
        [ "$(cat "$probe")" = '\(token)' ] || fail 'Không đọc lại được dữ liệu vừa ghi.'
        committed=1
        echo MANDROID_SYSTEM_OVERLAY_READY
        """
    }
}
