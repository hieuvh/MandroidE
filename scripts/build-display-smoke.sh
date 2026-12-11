#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
toolchain="${FRIDA_SMOKE_TOOLCHAIN:-$PWD/.research/frida-smoke-toolchain}"
java_home="${FRIDA_SMOKE_JAVA_HOME:-$toolchain/jdk/jdk-21.0.13.1+2/Contents/Home}"
platform="${FRIDA_SMOKE_ANDROID_JAR:-$toolchain/sdk/android-12/android.jar}"
build_tools="${FRIDA_SMOKE_BUILD_TOOLS:-$toolchain/sdk/android-37.0}"
out="$PWD/.research/display-smoke/apk"
mkdir -p "$out/classes" "$out/dex"
"$java_home/bin/javac" -source 8 -target 8 -bootclasspath "$platform" -d "$out/classes" Tests/DisplaySmoke/android/app/mandroide/displayprobe/MainActivity.java
"$java_home/bin/java" -cp "$build_tools/lib/d8.jar" com.android.tools.r8.D8 --min-api 31 --lib "$platform" --output "$out/dex" "$out"/classes/app/mandroide/displayprobe/*.class
"$build_tools/aapt2" link -I "$platform" --manifest Tests/DisplaySmoke/android/AndroidManifest.xml -o "$out/unsigned.apk"
(cd "$out/dex" && zip -q -u "$out/unsigned.apk" classes.dex)
if [[ ! -f "$out/test-key.p12" ]]; then
    "$java_home/bin/keytool" -genkeypair -keystore "$out/test-key.p12" -storepass android -keypass android -alias probe -keyalg RSA -keysize 2048 -validity 3650 -dname 'CN=MandroidE Disposable Display Test' >/dev/null 2>&1
fi
"$java_home/bin/java" -jar "$build_tools/lib/apksigner.jar" sign --ks "$out/test-key.p12" --ks-pass pass:android --key-pass pass:android --out "$out/probe.apk" "$out/unsigned.apk"
"$java_home/bin/java" -jar "$build_tools/lib/apksigner.jar" verify "$out/probe.apk"
