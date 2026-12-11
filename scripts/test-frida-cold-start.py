#!/usr/bin/env python3
"""Cold-boot regression on a marked, disposable Google Play API-32 library only."""
import argparse
from datetime import datetime, timezone
import fcntl
import json
import os
from pathlib import Path
import re
import subprocess
import time
import uuid

REPO = Path(__file__).resolve().parent.parent


def native_crashes(text):
    # Include background processes: a working fixture does not prove that
    # starting its environment left the rest of Android healthy.
    return [line for line in text.splitlines() if re.search(r"\bFatal signal \d+ \(", line)]


def stability_passed(client, crash_log):
    return client.get("passed") is True and not native_crashes(crash_log)


def validate_root(root, device_id):
    root = root.resolve()
    original = (Path.home() / "Library/Application Support/MandroidE").resolve()
    if root == original or root.is_relative_to(original):
        raise ValueError("Refusing the existing MandroidE library")
    if (root / ".regression-root").read_text().strip() != "disposable":
        raise ValueError("A disposable marker is required")
    profiles = json.loads((root / "devices.json").read_text())
    if len(profiles) != 1:
        raise ValueError("Exactly one disposable profile is required")
    profile = profiles[0]
    if (uuid.UUID(profile["id"]) != uuid.UUID(device_id)
            or not profile["name"].startswith("Regression ")
            or profile["androidVersion"] != 32
            or profile["imageFlavor"] != "google_apis_playstore"):
        raise ValueError("Expected the named Regression Google Play API-32 profile")
    return root, profile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--id", required=True)
    parser.add_argument("--out-dir", type=Path, required=True, help="A new output directory")
    parser.add_argument("--probe", type=Path, default=REPO / ".build/debug/MandroidEProbe")
    parser.add_argument("--client-python", type=Path, default=REPO / ".research/frida16-venv/bin/python")
    parser.add_argument("--agent", type=Path, default=REPO / ".research/frida-smoke/agent-legacy.js")
    parser.add_argument("--compat-script", type=Path, default=REPO / "Sources/MandroidE/Resources/Frida/api32-compat.js")
    parser.add_argument("--version", default="16.7.19")
    parser.add_argument("--iterations", type=int, choices=range(1, 31), default=10)
    parser.add_argument("--spawn-cycles", type=int, choices=range(1, 51), default=5)
    parser.add_argument("--deopt-stress", action="store_true")
    parser.add_argument("--require-suspend-all", action="store_true")
    parser.add_argument("--continue-after-failure", action="store_true")
    args = parser.parse_args()
    if not re.fullmatch(r"\d{1,3}\.\d{1,3}\.\d{1,3}", args.version):
        parser.error("Invalid Frida version")
    if args.require_suspend_all and args.version != "17.31.1":
        parser.error("--require-suspend-all requires --version 17.31.1")
    root, profile = validate_root(args.root, args.id)
    # Keep a venv's executable path: resolving its symlink bypasses pyvenv.cfg.
    client_python = str(args.client_python.absolute())
    subprocess.run([client_python, "-c", "import frida; assert frida.__version__ == " + repr(args.version)],
                   check=True, timeout=15)
    for file in [args.probe, args.agent, args.compat_script, REPO / ".research/frida-smoke/probe.apk"]:
        if not file.is_file():
            parser.error("Missing test input: " + str(file))
    # Match the app's data lock; never compete with a UI instance or another test.
    with (root / ".data-lock").open("a") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
        args.out_dir.mkdir(parents=True, exist_ok=False)
        report = {"started": datetime.now(timezone.utc).isoformat(), "version": args.version,
                  "writableSystem": profile.get("writableSystem", False),
                  "deoptimizationStress": args.deopt_stress, "requireSuspendAll": args.require_suspend_all,
                  "spawnCycles": args.spawn_cycles, "attachCycles": 2, "iterations": []}
        seen_boots = set()
        adb = root / "sdk/platform-tools/adb"
        expected_avd = "mandroide_" + str(uuid.UUID(args.id)).replace("-", "")

        def a(serial, *command):
            return subprocess.run([str(adb), "-s", serial, *command], check=True,
                                  capture_output=True, text=True, timeout=30).stdout.strip()

        for index in range(1, args.iterations + 1):
            tag = "cold-%02d" % index
            stop = (args.out_dir / (tag + ".stop")).resolve()
            server_log = args.out_dir / (tag + "-server.log")
            row = {"case": tag, "passed": False}
            serial = None
            environment = os.environ.copy()
            environment["MANDROIDE_PROBE_FRIDA_VERSION"] = args.version
            with server_log.open("w") as log:
                process = subprocess.Popen([str(args.probe.resolve()), "frida", str(root), args.id, str(stop)],
                                           stdout=log, stderr=subprocess.STDOUT, env=environment)
                try:
                    deadline = time.monotonic() + 180
                    while not (ready := re.search(r"FRIDA_READY (\S+) (\d+)", server_log.read_text())):
                        if process.poll() is not None or time.monotonic() >= deadline:
                            raise RuntimeError("Disposable server did not become ready")
                        time.sleep(0.2)
                    serial, port = ready.groups()
                    if a(serial, "emu", "avd", "name").splitlines()[0] != expected_avd:
                        raise RuntimeError("ADB serial no longer identifies the expected AVD")
                    boot = a(serial, "shell", "cat", "/proc/sys/kernel/random/boot_id")
                    if boot in seen_boots:
                        raise RuntimeError("Boot ID repeated; this is not a new cold boot")
                    seen_boots.add(boot)
                    row.update(bootID=boot, selinux=a(serial, "shell", "getenforce"))
                    marker = "/data/local/tmp/mandroide-coldspawn-" + str(uuid.UUID(args.id))
                    if index == 1:
                        a(serial, "shell", "if [ ! -e " + marker + " ]; then echo preserved > " + marker + "; fi")
                    row["userdataMarker"] = a(serial, "shell", "cat", marker)
                    if row["selinux"] != "Enforcing" or row["userdataMarker"] != "preserved":
                        raise RuntimeError("SELinux or preserved userdata marker changed")
                    client_result = args.out_dir / (tag + ".json")
                    command = [client_python, str(REPO / "scripts/test-frida-android12.py"),
                               "--adb", str(adb), "--serial", serial, "--avd", expected_avd,
                               "--host", "127.0.0.1:" + port, "--server-version", args.version, "--api", "32",
                               "--agent", str(args.agent.resolve()), "--api32-compat", "--deoptimize", "--main-thread",
                               "--compat-script", str(args.compat_script.resolve()),
                               "--spawn-cycles", str(args.spawn_cycles), "--attach-cycles", "2", "--diagnostics",
                               "--out", str(client_result.resolve())]
                    if args.deopt_stress:
                        command.append("--deopt-stress")
                    if args.require_suspend_all:
                        command.append("--require-suspend-all")
                    with (args.out_dir / (tag + "-client.log")).open("w") as output:
                        completed = subprocess.run(command, stdout=output, stderr=subprocess.STDOUT,
                                                   timeout=max(180, args.spawn_cycles * 10))
                    if not client_result.is_file():
                        raise RuntimeError("Client exited without a result; inspect " + tag + "-client.log")
                    client = json.loads(client_result.read_text())
                    # Read again after fixture cleanup, without clearing Android's log.
                    time.sleep(2)
                    crash_log = a(serial, "logcat", "-d", "-b", "crash", "-v", "threadtime")
                    (args.out_dir / (tag + "-all-crashes.txt")).write_text(crash_log)
                    row.update(fixturePassed=completed.returncode == 0 and client.get("passed") is True,
                               nativeCrashes=native_crashes(crash_log))
                    row["passed"] = completed.returncode == 0 and stability_passed(client, crash_log)
                except Exception as error:
                    row.update(passed=False, error=repr(error))
                finally:
                    stop.touch()
                    try:
                        row["serverExit"] = process.wait(timeout=60)
                        if row["serverExit"] != 0:
                            row["passed"] = False
                    except subprocess.TimeoutExpired:
                        row.update(passed=False, cleanupError="Owned probe did not exit; inspect its server log")
                    if serial:
                        forwards = subprocess.run([str(adb), "forward", "--list"], capture_output=True,
                                                  text=True, timeout=10)
                        owned = [line for line in forwards.stdout.splitlines() if line.startswith(serial + " ")]
                        row["remainingForwardsForSerial"] = owned
                        if forwards.returncode != 0 or owned:
                            row["passed"] = False
            report["iterations"].append(row)
            report["passed"] = len(report["iterations"]) == args.iterations and all(r["passed"] for r in report["iterations"])
            (args.out_dir / "summary.json").write_text(json.dumps(report, indent=2) + "\n")
            print(json.dumps(row), flush=True)
            if row.get("cleanupError") or (not row["passed"] and not args.continue_after_failure):
                break
    raise SystemExit(0 if report["passed"] else 1)


if __name__ == "__main__":
    main()
