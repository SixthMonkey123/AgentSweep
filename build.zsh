#!/bin/zsh
set -euo pipefail
project="${0:A:h}"
cd "$project"
mkdir -p dist
work=$(mktemp -d "$project/dist/assembly.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
product="$work/PineJetty.app"
mkdir -p "$product/Contents/MacOS" "$product/Contents/Resources/Rules"
arch=$(uname -m)
RUSTFLAGS="${RUSTFLAGS:-} --remap-path-prefix=$HOME=/build" cargo build --manifest-path Engine/Cargo.toml --locked --release
cp Engine/target/release/agentsweep-core "$product/Contents/MacOS/"
codesign --force --sign - "$product/Contents/MacOS/agentsweep-core"
xcrun swiftc -swift-version 5 -target "$arch-apple-macosx15.0" -module-name PineJetty -O Sources/*.swift -o "$product/Contents/MacOS/PineJetty"
(cd "$work" && xcrun swift "$project/Resources/Icon.swift")
iconutil -c icns "$work/AppIcon.iconset" -o "$product/Contents/Resources/AppIcon.icns"
cp Resources/Info.plist "$product/Contents/"
cp LICENSE Resources/RustNotices.txt Resources/LICENSES.txt Resources/{en,zh}.txt "$product/Contents/Resources/"
cp Resources/CommonApps.json Resources/CodexReview.json docs/WORKSPACE.md PRIVACY.md NOTICE.md "$product/Contents/Resources/"
cp Rules/*.json "$product/Contents/Resources/Rules/"
cp Runtime/libpinejetty_license.dylib "$product/Contents/MacOS/"
cp Runtime/LicenseNotices.txt "$product/Contents/Resources/"
codesign --force --sign - "$product"
codesign --verify --strict --deep "$product"
if [[ -e dist/PineJetty.app ]]; then
  mv dist/PineJetty.app "$work/previous.app"
fi
mv "$product" dist/PineJetty.app
version="PineJetty-$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' Resources/Info.plist)"
archive="$version-macOS-$arch.zip"
manifest="$version-SHA256SUMS.txt"
ditto -c -k --keepParent --norsrc --noextattr dist/PineJetty.app "$work/$archive"
# Keep existing checksums for other artifacts, even if they were built on another host.
if [[ -f "dist/$manifest" ]]; then
  awk -v file="$archive" '$2 != file && $2 != "*" file' "dist/$manifest" > "$work/$manifest"
fi
(cd "$work" && shasum -a 256 "$archive" >> "$manifest")
mv "$work/$archive" "dist/$archive"
mv "$work/$manifest" "dist/$manifest"
print "Created dist/PineJetty.app"

