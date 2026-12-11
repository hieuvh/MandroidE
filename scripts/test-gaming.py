#!/usr/bin/env python3
"""Verify touch injection and hardware settings on disposable AOSP machines."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--probe", type=Path, required=True)
    parser.add_argument("--apk", type=Path, required=True)
    parser.add_argument("--api", type=int, choices=range(31, 36), default=35)
    parser.add_argument("--runtime-root", type=Path, default=Path.home() / "Library/Application Support/MandroidE")
    parser.add_argument("--work-dir", type=Path)
    parser.add_argument("--keep-data", action="store_true", help="Keep the disposable AVD for subsequent native UI checks")
    args = parser.parse_args()
    runtime = args.runtime_root.resolve()
    if not (runtime / f"sdk/system-images/android-{args.api}/default/arm64-v8a/system.img").is_file():
        raise SystemExit(f"Requires the installed API {args.api} AOSP ARM64 runtime.")
    work = args.work_dir.resolve() if args.work_dir else Path(tempfile.mkdtemp(prefix="mandroide-gaming-smoke-"))
    if args.work_dir:
        work.mkdir(parents=True, exist_ok=False)
    root = work / "data"
    root.mkdir()
    (root / "sdk").symlink_to(runtime / "sdk", target_is_directory=True)
    receipt = "runtime-receipt.json" if args.api == 35 else f"runtime-receipt-{args.api}-default.json"
    shutil.copy2(runtime / receipt, root / receipt)
    server = runtime / "tools/scrcpy-server-v5.0.1"
    if server.is_file():
        (root / "tools").mkdir()
        shutil.copy2(server, root / "tools" / server.name)
    (root / "devices.json").write_text("[]")
    (root / ".gaming-smoke-root").write_text("disposable")
    probe = work / "MandroidEProbe"
    shutil.copy2(args.probe.resolve(), probe)
    print(f"Disposable root: {root}", flush=True)
    log_path = work / "probe.log"
    with log_path.open("w") as log:
        process = subprocess.Popen([str(probe), "gaming-smoke", str(root), str(args.apk.resolve()), str(args.api)],
                                   stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        for line in process.stdout:
            print(line, end="", flush=True)
            log.write(line)
            log.flush()
        status = process.wait()
    if status or "GAMING_SMOKE_PASSED" not in log_path.read_text():
        raise SystemExit(f"Gaming smoke failed; disposable data is preserved at {work}")
    (work / "result.json").write_text(json.dumps({"passed": True, "androidAPI": args.api,
        "checks": ["720x1280 at 320 DPI", "1280x720 at 240 DPI", "8 GB userdata", "four simultaneous pointers and coordinates",
                   "WASD release preserves mouse contacts", "POINTER_DOWN/POINTER_UP/final UP", "stream stop releases held contacts",
                   "FPS camera + WASD + fire + aim", "camera rebase preserves other held contacts"],
        "physicalTrackpadTested": False, "log": "probe.log"}, indent=2))
    if not args.keep_data:
        shutil.rmtree(root)
    probe.unlink()
    print(f"Passed; evidence retained at {work}", flush=True)


if __name__ == "__main__":
    main()
