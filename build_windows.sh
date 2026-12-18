#!/bin/sh
# Exporta Windows x64 no Linux/macOS. Requer Godot Standard 4.8 estável e templates 4.8.
set -eu
GODOT=${1:-godot}
case "$GODOT" in
    */*) GODOT="$(cd "$(dirname "$GODOT")" && pwd)/$(basename "$GODOT")" ;;
    *) GODOT="$(command -v "$GODOT")" ;;
esac
VERSION=$("$GODOT" --version)
case "$VERSION" in
    4.8.stable.official.*) ;;
    *) printf 'Use Godot Standard 4.8 stable oficial. Encontrado: %s\n' "$VERSION" >&2; exit 1 ;;
esac
cd "$(dirname "$0")"
PROJECT="$PWD"
OUT="$PROJECT/FINAL_GAME"
mkdir -p "$OUT"
WORK=$(mktemp -d "$OUT/_build.XXXXXX")
trap 'rm -f -- "$WORK/Cuboterra.exe"; rmdir -- "$WORK"' EXIT
"$GODOT" --headless --path "$PROJECT" --import
"$GODOT" --headless --path "$PROJECT" --script res://tools/check_release.gd
"$GODOT" --headless --path "$PROJECT" --export-release "Windows Desktop" "$WORK/Cuboterra.exe"
test -s "$WORK/Cuboterra.exe"
(cd "$WORK" && "$GODOT" --headless --main-pack "$WORK/Cuboterra.exe" --script "$PROJECT/tools/check_release.gd")
mv -f -- "$WORK/Cuboterra.exe" "$OUT/Cuboterra.exe"
printf 'Pronto: %s\n' "$OUT/Cuboterra.exe"
