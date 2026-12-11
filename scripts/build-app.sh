#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export CLANG_MODULE_CACHE_PATH="$PWD/.build/module-cache"
export SWIFTPM_MODULECACHE_OVERRIDE="$PWD/.build/module-cache"
swift build -c release --disable-sandbox --cache-path .build/cache --config-path .build/config --security-path .build/security
binary_dir=$(swift build -c release --show-bin-path --disable-sandbox --cache-path .build/cache --config-path .build/config --security-path .build/security)
app="${MANDROIDE_BUILD_APP_PATH:-$PWD/dist/MandroidE.app}"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary_dir/MandroidE" "$app/Contents/MacOS/MandroidE"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp LICENSE "$app/Contents/Resources/LICENSE.txt"
cp Resources/ThirdPartyNotices.txt "$app/Contents/Resources/"
cp Resources/Apache-2.0-scrcpy.txt "$app/Contents/Resources/"
mkdir -p "$app/Contents/Resources/Frida"
cp Sources/MandroidE/Resources/Frida/*.js "$app/Contents/Resources/Frida/"
swift scripts/generate-icon.swift "$app/Contents/Resources"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
printf 'Ứng dụng đã tạo: %s\n' "$app"
