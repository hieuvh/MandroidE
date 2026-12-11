#!/usr/bin/env python3
"""Run Core regression and fixture-only Frida clients in an explicitly disposable root."""
import argparse
import json
from pathlib import Path
import subprocess
import threading
import time

REPO = Path(__file__).resolve().parent.parent


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--root", type=Path, required=True)
    parser.add_argument("--id", required=True)
    parser.add_argument("--probe", type=Path, default=REPO / ".build/out/Products/Debug/MandroidEProbe")
    parser.add_argument("--continue-frida-failure", action=argparse.BooleanOptionalAction, default=True,
                        help="Finish other disposable checks after a client failure (default); report and exit status still fail")
    args = parser.parse_args()
    root = args.root.resolve()
    if (root / ".regression-root").read_text().strip() != "disposable":
        raise SystemExit("Refusing an unmarked data root")
    ready = root / "regression-frida-ready.json"
    result = root / "regression-frida-result.json"
    for old in [ready, result]:
        if old.exists():
            old.rename(old.with_name(old.name + ".previous-" + str(time.time_ns())))
    log_path = root / "regression-journey.log"
    command = [str(args.probe.resolve()), "regression", str(root), args.id,
               str(REPO / ".research/display-smoke/apk/probe.apk")]
    if args.continue_frida_failure:
        command.append("--continue-frida-failure")
    with log_path.open("w") as log:
        process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)

        def capture():
            for line in process.stdout:
                print(line, end="", flush=True)
                log.write(line)
                log.flush()

        reader = threading.Thread(target=capture, daemon=True)
        reader.start()
        client_ran = False
        while process.poll() is None:
            if ready.exists() and not client_ran:
                client_ran = True
                endpoint = json.loads(ready.read_text())
                legacy = endpoint["version"].startswith("16.")
                python = REPO / (".research/frida16-venv/bin/python" if legacy else ".research/frida-venv/bin/python")
                agent = REPO / (".research/frida-smoke/agent-legacy.js" if legacy else ".research/frida-smoke/agent.js")
                common = [str(python), str(REPO / "scripts/test-frida-android12.py"),
                          "--adb", str(root / "sdk/platform-tools/adb"), "--serial", endpoint["serial"],
                          "--avd", "mandroide_" + args.id.lower().replace("-", ""),
                          "--host", "127.0.0.1:" + endpoint["port"], "--api", str(endpoint["api"]),
                          "--server-version", endpoint["version"],
                          "--agent", str(agent), "--main-thread"]
                if endpoint["api"] == 32 and endpoint["version"] in ["16.7.19", "17.31.1"]:
                    common.extend(["--api32-compat", "--deoptimize"])
                elif legacy:
                    common.append("--deoptimize")
                runs = []
                for name, options in [("reattach", ["--attach-cycles", "3"]),
                                      ("fresh", ["--fresh-attach", "--attach-cycles", "1"])]:
                    output = root / ("frida-" + name + ".json")
                    if output.exists():
                        output.rename(output.with_name(output.name + ".previous-" + str(time.time_ns())))
                    with (root / ("frida-" + name + ".log")).open("w") as client_log:
                        try:
                            completed = subprocess.run(common + options + ["--out", str(output)],
                                                       stdout=client_log, stderr=subprocess.STDOUT, timeout=180)
                            value = json.loads(output.read_text()) if output.exists() else {"passed": False}
                            value["passed"] = completed.returncode == 0 and value.get("passed") is True
                            runs.append({**value, "name": name, "status": completed.returncode})
                        except Exception as error:
                            runs.append({"name": name, "passed": False, "error": repr(error)})
                    print("FRIDA_CLIENT", name, "passed=" + str(runs[-1].get("passed", False)), flush=True)
                    if not runs[-1].get("passed"):
                        break
                final = {"passed": len(runs) == 2 and all(run.get("passed") for run in runs), "runs": runs}
                temporary = result.with_suffix(".tmp")
                temporary.write_text(json.dumps(final, indent=2))
                temporary.replace(result)
            time.sleep(0.2)
        reader.join(timeout=10)
        status = process.wait()
    report_path = root / "regression-results.json"
    report = json.loads(report_path.read_text()) if report_path.exists() else {"passed": False}
    print("REGRESSION_RESULT", str(report_path), "passed=" + str(report.get("passed", False)), flush=True)
    raise SystemExit(status if status else (0 if report.get("passed") else 1))


if __name__ == "__main__":
    main()
