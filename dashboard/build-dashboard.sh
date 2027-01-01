#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
build="${BUILD_DIR:-$PWD/build}"
app="$build/Claude Privacy Watch.app"
if [[ -e "$app" ]]; then
  echo "Move the previous app out of build before rebuilding." >&2
  exit 1
fi
mkdir -p "$build"/{engine/src,modules,Watch.iconset}
cp package.blood "$build/engine/"
cp PrivacyEngine.blood "$build/engine/src/watch.blood"
(
  cd "$build/engine"
  blood load .
  blood test --release
  blood build --release -o "$build/PrivacyEngine"
)
flags=(-swift-version 5 -enable-bare-slash-regex -module-cache-path "$build/modules" -target arm64-apple-macos15.0 -file-prefix-map "$PWD"=.)
swiftc "${flags[@]}" Icon.swift -o "$build/draw-icon"
"$build/draw-icon" "$build/Watch.iconset" "$build/Watch.icns"
swiftc "${flags[@]}" -O -parse-as-library Application.swift Monitor.swift Evidence.swift Summit.swift Dashboard.swift -o "$build/PrivacyWatch"
mkdir -p "$app/Contents"/{MacOS,Resources/Notices,Helpers}
cp Info.plist "$app/Contents/"
cp "$build/PrivacyWatch" "$app/Contents/MacOS/"
cp "$build/PrivacyEngine" "$app/Contents/Helpers/"
cp "$build/Watch.icns" "$app/Contents/Resources/"
cp BLOOD-LICENSE.txt THIRD-PARTY-NOTICES.md UNICODE-LICENSE.txt "$app/Contents/Resources/Notices/"
codesign --force --sign - "$app/Contents/Helpers/PrivacyEngine"
codesign --force --sign - "$app"
echo "$app"
