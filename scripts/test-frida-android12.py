#!/usr/bin/env python3
"""Exercise only MandroidE's disposable APK through an explicit Frida endpoint."""
import argparse
from datetime import datetime, timezone
import hashlib
import json
from pathlib import Path
import queue
import subprocess
import threading
import time
import uuid

import frida

PACKAGE = "app.mandroide.fridaprobe"
ROOT = Path(__file__).resolve().parent.parent


def event_handlers(target):
    # Frida uses the callback's positional arity to include/exclude the sender.
    def detached(reason, crash):
        target.put({"type": "detached", "reason": reason, "crash": str(crash)})

    def message(value, data):
        target.put(value)

    return detached, message


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--adb", required=True)
    parser.add_argument("--serial", required=True)
    parser.add_argument("--avd", help="Require this disposable AVD identity before installing the fixture")
    parser.add_argument("--api", type=int, choices=range(31, 36), default=31,
                        help="Expected disposable Android API; defaults to the existing Android 12 journey")
    parser.add_argument("--host", required=True, help="127.0.0.1:<port copied from MandroidE>")
    parser.add_argument("--server-version", help="Require an exact client/server version pair")
    parser.add_argument("--fresh-attach", action="store_true", help="Launch a fresh Activity normally for the attach phase")
    parser.add_argument("--deoptimize", action="store_true", help="Deoptimize only the fixture's ART methods before hooking")
    parser.add_argument("--deopt-stress", action="store_true", help="Run two native Java workers with changing stack depths during deoptimization")
    parser.add_argument("--api32-compat", action="store_true", help="Validate ART layout and enable MandroidE's API-32 deoptimization wrapper")
    parser.add_argument("--compat-script", type=Path, default=ROOT / "Sources/MandroidE/Resources/Frida/api32-compat.js",
                        help="Explicit compatibility source for isolated regression experiments")
    parser.add_argument("--require-suspend-all", action="store_true", help="Require live evidence that the Frida 17 ART synchronization fix is active")
    parser.add_argument("--agent", type=Path, default=ROOT / ".research/frida-smoke/agent.js")
    parser.add_argument("--attach-cycles", type=int, choices=range(1, 11), default=1)
    parser.add_argument("--spawn-cycles", type=int, choices=range(1, 51), default=1,
                        help="Repeat fresh suspended spawn before the attach phases")
    parser.add_argument("--attach-only", action="store_true", help="Test independent attach without running spawn first")
    parser.add_argument("--main-thread", action="store_true", help="Install/deoptimize Java hooks on Android's main thread")
    parser.add_argument("--diagnostics", action="store_true", help="Record spawn lifecycle and disposable-guest crash logs")
    parser.add_argument("--process-snapshots", action="store_true", help="Also read /proc at checkpoints (perturbs spawn timing)")
    parser.add_argument("--out", type=Path, default=ROOT / ".research/frida-smoke/result.json")
    args = parser.parse_args()
    if args.api32_compat and (args.api != 32 or not args.deoptimize or not args.main_thread):
        parser.error("--api32-compat requires --api 32 --deoptimize --main-thread")
    if args.deopt_stress and not args.deoptimize:
        parser.error("--deopt-stress requires --deoptimize")
    if args.require_suspend_all and (not args.api32_compat or args.server_version != "17.31.1"):
        parser.error("--require-suspend-all requires --api32-compat --server-version 17.31.1")
    report = {"started": datetime.now(timezone.utc).isoformat(), "client": frida.__version__, "checks": [],
              "agent": args.agent.name, "freshAttach": args.fresh_attach, "deoptimize": args.deoptimize,
              "mainThread": args.main_thread, "spawnCycles": 0 if args.attach_only else args.spawn_cycles,
              "attachCycles": args.attach_cycles}
    report["api32Compatibility"] = args.api32_compat
    report["deoptimizationStress"] = args.deopt_stress
    device = None
    pid = None
    session = None
    scripts = []
    fixture_installed = False

    def adb(*command):
        return subprocess.run([args.adb, "-s", args.serial, *command], check=True,
                              capture_output=True, text=True, timeout=30).stdout.strip()

    def check(name, **evidence):
        report["checks"].append({"name": name, "passed": True, **evidence})
        print(json.dumps(report["checks"][-1]), flush=True)

    def log_for_pid():
        return adb("logcat", "-d", "--pid=" + str(pid), "-v", "brief", "-s", "MandroidEFridaProbe:I", "*:S")

    def checkpoint(stage):
        if not args.diagnostics:
            return
        entry = {"stage": stage, "at": datetime.now(timezone.utc).isoformat()}
        if pid and (args.process_snapshots or stage == "failure"):
            try:
                # A suspended child can still retain its parent's argv. Keep
                # name, UID and fork identity together instead of guessing.
                entry["process"] = adb("shell", "cat", "/proc/" + str(pid) + "/status", "/proc/" + str(pid) + "/cmdline")
            except Exception as error:
                entry["snapshotError"] = repr(error)
        report.setdefault("timeline", []).append(entry)

    try:
        if args.server_version:
            assert frida.__version__ == args.server_version, "Frida client/server version mismatch"
            check("client-server-version", version=args.server_version)
        api = adb("shell", "getprop", "ro.build.version.sdk")
        assert api == str(args.api), "This test requires API " + str(args.api) + ", got " + api
        avd = adb("emu", "avd", "name").splitlines()[0]
        if args.avd:
            assert avd == args.avd, "ADB serial no longer belongs to the expected disposable AVD"
        report.update(api=api, avd=avd, serial=args.serial, endpoint=args.host)
        if args.diagnostics:
            report["bootID"] = adb("shell", "cat", "/proc/sys/kernel/random/boot_id")
            report["uptimeBeforeInstall"] = adb("shell", "cat", "/proc/uptime")
        # The APK has no permissions and no networking code. Never target other packages.
        adb("install", "-r", "-t", str(ROOT / ".research/frida-smoke/probe.apk"))
        fixture_installed = True
        adb("shell", "am", "force-stop", PACKAGE)
        device = frida.get_device_manager().add_remote_device(args.host)
        bundle = args.agent.read_text()
        prelude = args.compat_script.read_text() if args.api32_compat else ""
        report["inputSHA256"] = {"agent": hashlib.sha256(args.agent.read_bytes()).hexdigest(),
                                 "apk": hashlib.sha256((ROOT / ".research/frida-smoke/probe.apk").read_bytes()).hexdigest()}
        if args.api32_compat:
            report["inputSHA256"]["compatibility"] = hashlib.sha256(prelude.encode()).hexdigest()

        phases = ([] if args.attach_only else ["spawn"] * args.spawn_cycles) + ["attach"] * args.attach_cycles
        spawn_pids = set()
        for phase in phases:
            cancellable = frida.Cancellable()
            timer = threading.Timer(60, cancellable.cancel)
            timer.daemon = True
            timer.start()
            resumed = phase != "spawn"
            try:
                with cancellable:
                    if phase == "spawn":
                        checkpoint("before-spawn")
                        pid = device.spawn([PACKAGE])
                        checkpoint("spawn-returned")
                        assert pid > 1
                        assert pid not in spawn_pids, "Fresh spawn reused the previous fixture PID"
                        spawn_pids.add(pid)
                        check("spawn", pid=pid, suspended=True)
                    else:
                        if args.fresh_attach or pid is None:
                            adb("shell", "am", "force-stop", PACKAGE)
                            adb("shell", "am", "start", "-W", "-n", PACKAGE + "/.MainActivity")
                            pid = int(adb("shell", "pidof", PACKAGE))
                        actual = adb("shell", "pidof", PACKAGE)
                        assert actual == str(pid), "Fixture did not survive detach"

                    events = queue.Queue()
                    on_detached, on_message = event_handlers(events)
                    session = device.attach(pid)
                    checkpoint(phase + "-attached")
                    session.on("detached", on_detached)
                    native = session.create_script("rpc.exports = { ping() { return {pid: Process.id, arch: Process.arch, javaGlobal: typeof Java}; } };")
                    scripts.append(native)
                    native.load()
                    checkpoint(phase + "-native-loaded")
                    ping = native.exports_sync.ping()
                    assert ping["pid"] == pid and ping["arch"] == "arm64", ping
                    check(phase + "-native-attach", **ping)
                    if phase == "spawn":
                        # Expected Frida 17 behavior, covered by the bundled bridge below.
                        check("raw-api-java-bridge-detection", rawJavaGlobal=ping["javaGlobal"])

                    token = phase + "-" + uuid.uuid4().hex
                    script = session.create_script(prelude + "\nglobalThis.PROBE_TOKEN = " + json.dumps(token) + ";\nglobalThis.PROBE_API32_COMPAT = " + json.dumps(args.api32_compat) + ";\nglobalThis.PROBE_DEOPTIMIZE = " + json.dumps(args.deoptimize) + ";\nglobalThis.PROBE_MAIN_THREAD = " + json.dumps(args.main_thread) + ";\nglobalThis.PROBE_DEOPT_STRESS = " + json.dumps(args.deopt_stress) + ";\n" + bundle)
                    scripts.append(script)
                    script.on("message", on_message)
                    checkpoint(phase + "-before-java-load")
                    script.load()
                    checkpoint(phase + "-java-loaded")
                    if not resumed:
                        device.resume(pid)
                        resumed = True
                        checkpoint("spawn-resumed")
                    ready = None
                    compatibility = None
                    stress_workers = None
                    hooks = []
                    deadline = time.monotonic() + 25
                    while time.monotonic() < deadline and (ready is None or len(hooks) < 3):
                        try:
                            message = events.get(timeout=1)
                        except queue.Empty:
                            continue
                        assert message["type"] == "send", message
                        payload = message["payload"]
                        report.setdefault("events", []).append({"phase": phase, **payload})
                        if payload.get("kind") == "java-ready":
                            ready = payload
                        elif payload.get("kind") == "api32-compat":
                            compatibility = payload
                        elif payload.get("kind") == "deopt-stress":
                            stress_workers = payload.get("workers")
                        elif payload.get("kind") == "java-hook":
                            hooks.append(payload)
                    assert ready and len(hooks) == 3, "Java bridge or Activity callback timed out"
                    if args.deopt_stress:
                        assert stress_workers == 2, "Concurrent Java stress was not active"
                        check(phase + "-deoptimization-stress", workers=stress_workers)
                    # A suspended spawn may still have zygote's process name.
                    # Once resumed, prove the tested PID identifies our APK.
                    assert adb("shell", "pidof", PACKAGE) == str(pid), "Frida PID does not identify the disposable fixture"
                    if args.api32_compat:
                        assert args.api == 32 and compatibility and compatibility.get("applied") is True, compatibility
                        assert compatibility.get("api") == 32 and compatibility.get("architecture") == "arm64", compatibility
                        assert compatibility.get("deoptimizationEnabledOffset") == 336, compatibility
                        if args.require_suspend_all:
                            assert compatibility.get("suspendAll") is True and compatibility.get("fridaVersion") == "17.31.1", compatibility
                        check(phase + "-art-layout", **compatibility)
                    assert ready["available"] and ready["baseline"] == "original:control", ready
                    for hook in hooks:
                        assert hook["token"] == token and hook["input"].startswith(token + ":"), hook
                        assert hook["original"] == "original:" + hook["input"], hook
                        assert hook["replacement"] == "hooked:" + hook["input"], hook
                    deadline = time.monotonic() + 5
                    while hook["replacement"] not in log_for_pid():
                        assert time.monotonic() < deadline, "Activity did not observe hooked return value"
                        time.sleep(0.2)
                    check(phase + "-java-hook", pid=pid, baseline=ready["baseline"], **hook,
                          activityObservedReplacement=True, callbackCount=len(hooks))
                    assert script.exports_sync.cleanup()
                    time.sleep(1)
                    for loaded in reversed(scripts):
                        loaded.unload()
                    scripts.clear()
                    session.detach()
                    session = None
                    # Prove detaching restores the method while the same Activity keeps ticking.
                    deadline = time.monotonic() + 5
                    while "original:" + token + ":" not in log_for_pid():
                        assert time.monotonic() < deadline, "Original Java method was not restored"
                        time.sleep(0.2)
                    check(phase + "-detach-restores-java", pid=pid)
            finally:
                timer.cancel()
                if phase == "spawn" and not resumed and pid:
                    try:
                        device.resume(pid)
                    except Exception:
                        pass
        report["passed"] = True
    except Exception as error:
        report.update(passed=False, error=repr(error))
        checkpoint("failure")
        print("FAILED", repr(error)[:1500], flush=True)
    finally:
        if args.diagnostics and fixture_installed:
            try:
                crash_log = args.out.with_name(args.out.stem + "-crash.txt")
                crash_log.parent.mkdir(parents=True, exist_ok=True)
                crash_log.write_text(adb("logcat", "-d", "-b", "crash", "-v", "threadtime"))
                report["crashLog"] = crash_log.name
                if pid:
                    args.out.with_name(args.out.stem + "-process-log.txt").write_text(adb("logcat", "-d", "--pid=" + str(pid), "-v", "threadtime"))
            except Exception as error:
                report["diagnosticsError"] = repr(error)
        for script in reversed(scripts):
            try:
                script.unload()
            except Exception:
                pass
        if session:
            try:
                session.detach()
            except Exception:
                pass
        # spawn() can time out after Android has already created a process,
        # without returning its PID. Clean the installed fixture in that case too.
        if fixture_installed:
            try:
                adb("shell", "am", "force-stop", PACKAGE)
            except Exception as error:
                report["cleanupError"] = repr(error)
                report["passed"] = False
        report["finished"] = datetime.now(timezone.utc).isoformat()
        args.out.parent.mkdir(parents=True, exist_ok=True)
        args.out.write_text(json.dumps(report, indent=2) + "\n")
    raise SystemExit(0 if report["passed"] else 1)


if __name__ == "__main__":
    main()
