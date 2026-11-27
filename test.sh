#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/pixera-cue-test.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
xcrun swiftc -swift-version 6 -module-cache-path "$scratch/module-cache" -o "$scratch/smoke" \
  "$project/Sources/CueCore.swift" "$project/Sources/CompanionExport.swift" "$project/Tests/Smoke.swift"
"$scratch/smoke" "$@"
