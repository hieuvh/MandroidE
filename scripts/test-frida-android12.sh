#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ $# -lt 2 || ! "$2" =~ ^[0-9]{1,5}$ ]]; then
  echo 'Usage: bash scripts/test-frida-android12.sh <adb-serial> <Frida-port-from-MandroidE> [Python test options]' >&2
  exit 2
fi
serial="$1"
port="$2"
if (( 10#$port < 1 || 10#$port > 65535 )); then exit 2; fi
shift 2
python="${FRIDA_TEST_PYTHON:-$PWD/.research/frida16-venv/bin/python}"
adb="${FRIDA_TEST_ADB:-$HOME/Library/Application Support/MandroidE/sdk/platform-tools/adb}"
exec "$python" scripts/test-frida-android12.py --adb "$adb" --serial "$serial" \
  --host "127.0.0.1:$port" --agent "$PWD/.research/frida-smoke/agent-legacy.js" \
  --deoptimize --main-thread --attach-cycles 3 "$@"
