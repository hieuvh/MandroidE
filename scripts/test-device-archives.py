#!/usr/bin/env python3
"""Boot disposable AOSP machines to verify backup/clone/restore end to end."""
import argparse
import json
from pathlib import Path
import shutil
import subprocess
import tempfile


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--probe", type=Path, required=True)
    parser.add_argument("--runtime-root", type=Path, default=Path.home() / "Library/Application Support/MandroidE")
    parser.add_argument("--work-dir", type=Path)
    args = parser.parse_args()
    runtime = args.runtime_root.resolve()
    if not (runtime / "sdk/system-images/android-35/default/arm64-v8a/system.img").is_file():
        raise SystemExit("Requires the installed Android 15 AOSP ARM64 runtime; no runtime is downloaded by this test.")
    if args.work_dir:
        work = args.work_dir.resolve()
        work.mkdir(parents=True, exist_ok=False)
    else:
        work = Path(tempfile.mkdtemp(prefix="mandroide-archive-smoke-"))
    root = work / "data"
    root.mkdir()
    (root / "sdk").symlink_to(runtime / "sdk", target_is_directory=True)
    shutil.copy2(runtime / "runtime-receipt.json", root / "runtime-receipt.json")
    (root / "devices.json").write_text("[]")
    (root / ".archive-smoke-root").write_text("disposable")
    log_path = work / "probe.log"
    print(f"Disposable root: {root}", flush=True)
    print(f"Log: {log_path}", flush=True)
    command = [str(args.probe.resolve()), "archive-smoke", str(root), str(work / "proof.mandroidebackup")]
    with log_path.open("w") as log:
        process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
        for line in process.stdout:
            print(line, end="", flush=True)
            log.write(line)
            log.flush()
        status = process.wait()
    if status or "ARCHIVE_SMOKE_PASSED" not in log_path.read_text():
        raise SystemExit(f"Archive smoke failed; disposable data is preserved at {work}")
    (work / "result.json").write_text(json.dumps({"passed": True, "androidAPI": 35,
        "checks": ["backup", "clone boots after deleting source", "restore as new boots", "replace existing restores userdata"],
        "log": "probe.log"}, indent=2))
    # rmtree unlinks the SDK symlink; it does not traverse the shared runtime.
    shutil.rmtree(root)
    shutil.rmtree(work / "proof.mandroidebackup")
    print(f"Passed; evidence retained at {work}", flush=True)


if __name__ == "__main__":
    main()
