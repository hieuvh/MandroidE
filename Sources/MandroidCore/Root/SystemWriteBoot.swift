import Foundation

/// Mount before zygote executes on Magisk guests. A late overlay changes the
/// executable's device/inode identity and hides Magisk's nested bootstrap mounts,
/// which prevents Frida from recognizing newly forked Android processes.
public struct SystemWriteBootPlan: Sendable {
    public static let scriptPath = "/data/adb/post-fs-data.d/mandroide-system-rw.sh"
    public static let bootIDPath = SystemWritePlan.directory + "/early-boot-id"
    private static let templateID = UUID(uuidString: "6DA0AF37-0D6D-4F26-BD44-FB1AE94B534F")!
    public init() {}

    public var bootScript: String {
        let q = ShellQuoting.quote
        let template = SystemWritePlan(id: Self.templateID)
        return """
        #!/system/bin/sh
        # MandroidE-system-rw-boot-v1
        [ ! -L \(q(SystemWritePlan.directory + "/enabled")) ] || exit 1
        [ "$(cat \(q(SystemWritePlan.directory + "/enabled")) 2>/dev/null)" = 1 ] || exit 0
        set -eu
        umask 077
        base=\(q(SystemWritePlan.directory))
        [ ! -L "$base" ] && [ ! -L "$base/owner" ] && [ "$(cat "$base/owner")" = MandroidE-system-rw-v1 ] || exit 1
        [ ! -L "$base/boot.log" ] && [ ! -L \(q(Self.bootIDPath)) ] || exit 1
        exec > "$base/boot.log" 2>&1
        nonce="$(cat /proc/sys/kernel/random/uuid)"
        case "$nonce" in ''|*[!a-fA-F0-9-]*) exit 1;; esac
        setup="$(printf '%s' \(q(template.setupScript)) | sed "s/\(template.token)/$nonce/g")"
        /system/bin/sh -c "$setup"
        probe="/system/.mandroide-rw-check-$nonce"
        if [ ! -L "$probe" ] && [ "$(cat "$probe")" = "$nonce" ]; then rm -f "$probe"; fi
        cat /proc/sys/kernel/random/boot_id > \(q(Self.bootIDPath))
        echo MANDROID_EARLY_SYSTEM_READY
        """ + "\n"
    }

    public var installScript: String {
        let q = ShellQuoting.quote
        let staging = Self.scriptPath + ".new-" + UUID().uuidString.lowercased()
        return """
        set -eu
        umask 077
        base=\(q(SystemWritePlan.directory))
        script=\(q(Self.scriptPath))
        fresh=\(q(staging))
        for item in /data/adb /data/adb/post-fs-data.d "$base" "$base/owner" "$base/enabled" "$script"; do
          [ ! -L "$item" ] || { echo "MandroidE: Refusing symlink $item" >&2; exit 1; }
        done
        if [ -d "$base" ]; then
          [ "$(cat "$base/owner")" = MandroidE-system-rw-v1 ] || { echo 'MandroidE: Backing storage is not owned by MandroidE.' >&2; exit 1; }
        else
          mkdir -p /data/adb
          mkdir "$base"
          printf '%s' MandroidE-system-rw-v1 > "$base/owner"
        fi
        mkdir -p /data/adb/post-fs-data.d
        if [ -e "$script" ]; then
          grep -q '^# MandroidE-system-rw-boot-v1$' "$script" || { echo 'MandroidE: Refusing to overwrite another boot script.' >&2; exit 1; }
        fi
        set -C
        exec 3> "$fresh"
        set +C
        trap 'rm -f "$fresh"' EXIT
        printf '%s' \(q(bootScript)) >&3
        exec 3>&-
        chmod 0700 "$fresh"
        changed=0
        if ! { [ -f "$script" ] && [ -x "$script" ] && cmp -s "$fresh" "$script"; }; then
          mv "$fresh" "$script"
          changed=1
        fi
        if [ "$(cat "$base/enabled" 2>/dev/null)" != 1 ]; then
          printf 1 > "$base/enabled"
          changed=1
        fi
        if [ "$changed" = 1 ]; then echo MANDROID_BOOT_INSTALLED; else echo MANDROID_BOOT_UNCHANGED; fi
        sync
        """
    }

    public var disableScript: String {
        let q = ShellQuoting.quote
        return """
        set -eu
        base=\(q(SystemWritePlan.directory))
        [ ! -L "$base" ] && [ ! -L "$base/enabled" ] && [ "$(cat "$base/owner")" = MandroidE-system-rw-v1 ]
        printf 0 > "$base/enabled"
        sync
        """
    }
}
