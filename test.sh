#!/bin/bash
set -euo pipefail
project="$(cd "$(dirname "$0")" && pwd)"
scratch="$(mktemp -d "${TMPDIR:-/tmp}/pixera-cue-test.XXXXXXXX")"
trap 'rm -rf "$scratch"' EXIT
python3 "$project/Tools/drittlizenzen.py" --pruefen
xcrun swiftc -swift-version 6 -module-cache-path "$scratch/module-cache" -o "$scratch/smoke" \
  "$project/Sources/CueCore.swift" "$project/Sources/CompanionExport.swift" "$project/Tests/Smoke.swift"
if [[ "${1:-}" == "--companion" ]]; then
  resources="${2:-/Applications/Companion.app}/Contents/Resources"
  "$resources/node-runtimes/node26/bin/node" "$project/Tests/CompanionIntegration.mjs" "$resources" "$scratch"
  exit
fi
"$scratch/smoke" "$@"
