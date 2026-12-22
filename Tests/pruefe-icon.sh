#!/bin/bash
# Prüft ein .icns: macOS muss es lesen können und es muss alle Größen
# enthalten, die der Finder und das Dock brauchen – jede auch in Retina.
#
#   Tests/pruefe-icon.sh <icns> <arbeitsordner>
set -euo pipefail

icon="$1"
work="$2"

if [[ ! -s "$icon" ]]; then
  printf 'Icon fehlt oder ist leer: %s\n' "$icon" >&2
  exit 1
fi
if [[ "$(head -c 4 "$icon")" != "icns" ]]; then
  printf 'Keine icns-Datei: %s\n' "$icon" >&2
  exit 1
fi

rm -rf "$work.iconset"
mkdir -p "$(dirname "$work")"
iconutil --convert iconset "$icon" --output "$work.iconset"

fehlt=0
for groesse in 16 32 128 256 512; do
  for fassung in "" "@2x"; do
    datei="$work.iconset/icon_${groesse}x${groesse}${fassung}.png"
    if [[ ! -s "$datei" ]]; then
      printf 'Im Icon fehlt %sx%s%s\n' "$groesse" "$groesse" "$fassung" >&2
      fehlt=1
      continue
    fi
    faktor=1
    if [[ -n "$fassung" ]]; then faktor=2; fi
    erwartet=$((groesse * faktor))
    gemessen="$(sips -g pixelWidth "$datei" | awk '/pixelWidth/ {print $2}')"
    if [[ "$gemessen" != "$erwartet" ]]; then
      printf 'icon_%sx%s%s ist %s px breit, erwartet %s px\n' \
        "$groesse" "$groesse" "$fassung" "$gemessen" "$erwartet" >&2
      fehlt=1
    fi
  done
done
if [[ "$fehlt" -ne 0 ]]; then
  exit 1
fi

printf 'Icon ok: %s (16 bis 512 px, je einfach und Retina)\n' "$(basename "$icon")"
