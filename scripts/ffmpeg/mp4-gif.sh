#!/usr/bin/env bash
set -euo pipefail

[[ $# -ge 1 && -f "$1" ]] || { printf 'Usage: %s INPUT [SCALE]\n' "$0" >&2; exit 1; }
INPUT="$1"
NAME="${INPUT%.*}"
OPTMZD="$NAME-optimized.gif"
OUTPUT="$NAME.gif"
FPS=10
SCALE="${2:--1}"

command -v gifsicle >/dev/null 2>&1 || { printf 'gifsicle is required\n' >&2; exit 1; }

TMP="$(mktemp -d "${TMPDIR:-/tmp}/opencode-gif.XXXXXX")"
trap 'rm -rf "$TMP"' EXIT
PALETTE="$TMP/palette.png"

echo "Converting $INPUT to $OUTPUT"
ffmpeg -y -v error -i "$INPUT" -filter_complex "[0:v] palettegen" "$PALETTE"
ffmpeg -y -v error -i "$INPUT" -i "$PALETTE" \
  -filter_complex "[0:v] fps=$FPS,scale=$SCALE [new];[new][1:v] paletteuse" \
  "$OPTMZD"
gifsicle -O3 --lossy=100 "$OPTMZD" -o "$OUTPUT"
rm -f "$OPTMZD"
