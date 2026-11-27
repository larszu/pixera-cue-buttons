#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")" && pwd)"
build="${BUILD_DIR:-$project/build}"
if [[ "$build" != /* ]]; then build="$PWD/$build"; fi
bundle="$build/PIXERA Cue Buttons.app"
contents="$bundle/Contents"
work="$(mktemp -d "${TMPDIR:-/tmp}/pixera-cue-buttons.XXXXXXXX")"
trap 'rm -rf "$work"' EXIT
archs=(arm64 x86_64)
if [[ "${1:-}" == "--local" ]]; then archs=("$(uname -m)"); fi

mkdir -p "$build" "$contents/MacOS" "$contents/Resources/Fonts" "$build/module-cache"
binaries=()
for arch in "${archs[@]}"; do
  binary="$work/cue-buttons-$arch"
  xcrun swiftc -target "$arch-apple-macosx14.0" -swift-version 6 -O -disable-sandbox \
    -module-cache-path "$build/module-cache" -o "$binary" "$project"/Sources/*.swift
  binaries+=("$binary")
done
if [[ "${#binaries[@]}" -gt 1 ]]; then
  xcrun lipo -create "${binaries[@]}" -output "$contents/MacOS/PIXERACueButtons"
else
  cp "${binaries[0]}" "$contents/MacOS/PIXERACueButtons"
fi

xcrun swift -module-cache-path "$build/module-cache" "$project/Tools/MakeIcon.swift" "$contents/Resources/AppIcon.icns"

cp "$project/Resources/Info.plist" "$contents/Info.plist"
cp "$project"/Resources/Fonts/* "$contents/Resources/Fonts/"
codesign --force --sign - "$bundle"
codesign --verify --strict "$bundle"
printf '%s\n' "$bundle"
