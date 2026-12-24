#!/bin/bash
set -eu
cd "$(dirname "$0")"
name="claude snow everywhere"
app="$name.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp Info.plist "$app/"
cp Snowfall.icns "$app/Resources/"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
for arch in arm64 x86_64; do
  xcrun swiftc -target "$arch-apple-macosx13.0" -O -whole-module-optimization Sources/*.swift -o "$work/$arch"
done
xcrun lipo -create "$work/arm64" "$work/x86_64" -output "$app/MacOS/$name"
codesign --force --sign - --timestamp=none "$name.app"
codesign --verify --strict "$name.app"
