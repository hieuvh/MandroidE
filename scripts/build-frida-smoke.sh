#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
project="$PWD"
toolchain="${FRIDA_SMOKE_TOOLCHAIN:-$project/.research/frida-smoke-toolchain}"
java_home="${FRIDA_SMOKE_JAVA_HOME:-$toolchain/jdk/jdk-21.0.13.1+2/Contents/Home}"
platform="${FRIDA_SMOKE_ANDROID_JAR:-$toolchain/sdk/android-12/android.jar}"
build_tools="${FRIDA_SMOKE_BUILD_TOOLS:-$toolchain/sdk/android-37.0}"
python="${FRIDA_SMOKE_PYTHON:-$project/.research/frida-venv/bin/python}"
out="$project/.research/frida-smoke"
source_root="$project/Tests/FridaSmoke"
mkdir -p "$out/classes" "$out/dex"
"$java_home/bin/javac" -source 8 -target 8 -bootclasspath "$platform" -d "$out/classes" "$source_root"/android/app/mandroide/fridaprobe/*.java
"$java_home/bin/java" -cp "$build_tools/lib/d8.jar" com.android.tools.r8.D8 --min-api 31 --lib "$platform" --output "$out/dex" "$out"/classes/app/mandroide/fridaprobe/*.class
"$build_tools/aapt2" link -I "$platform" --manifest "$source_root/android/AndroidManifest.xml" -o "$out/probe-unsigned.apk"
(cd "$out/dex" && zip -q -u "$out/probe-unsigned.apk" classes.dex)
if [[ ! -f "$out/test-key.p12" ]]; then
  "$java_home/bin/keytool" -genkeypair -keystore "$out/test-key.p12" -storepass android -keypass android -alias probe -keyalg RSA -keysize 2048 -validity 3650 -dname 'CN=MandroidE Disposable Test Key' >/dev/null 2>&1
fi
"$java_home/bin/java" -jar "$build_tools/lib/apksigner.jar" sign --ks "$out/test-key.p12" --ks-pass pass:android --key-pass pass:android --out "$out/probe.apk" "$out/probe-unsigned.apk"
"$java_home/bin/java" -jar "$build_tools/lib/apksigner.jar" verify "$out/probe.apk"
# Frida 16 already supplies Java. This path needs no npm or Frida 17 compiler.
python3 - "$source_root/agent/agent.js" "$out/agent-legacy.js" <<'PY'
import sys
from pathlib import Path
Path(sys.argv[2]).write_text(Path(sys.argv[1]).read_text().replace(
    "import Java from 'frida-java-bridge';", "// Java is supplied by Frida 16's runtime."))
PY
if [[ "${FRIDA_SMOKE_LEGACY_ONLY:-0}" != 1 ]]; then
  test -d "$source_root/agent/node_modules/frida-java-bridge" || { echo 'Run npm ci --prefix Tests/FridaSmoke/agent first.' >&2; exit 1; }
  # Use the same compiler API as frida-compile without its interactive stdin loop.
"$python" - "$source_root/agent" "$out/agent.js" <<'PY'
import sys
from pathlib import Path
import frida
root = Path(sys.argv[1])
bundle = frida.Compiler().build(str(root / 'agent.js'), project_root=str(root), bundle_format='iife', source_maps='omitted')
Path(sys.argv[2]).write_text(bundle)
PY
fi
echo "Built $out/probe.apk and agent-legacy.js (plus agent.js unless legacy-only)."
