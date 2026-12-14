#!/bin/sh
# Gera FINAL_GAME/Cuboterra.exe (Windows 64 bits) a partir do Linux/macOS. Requer Godot Standard 4.7.2 e templates instalados.
# Uso: ./build_windows.sh /caminho/para/godot
set -eu
GODOT="${1:-godot}"
cd "$(dirname "$0")" || exit 1
mkdir -p FINAL_GAME
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --script res://tools/check_release.gd
"$GODOT" --headless --path . --export-release "Windows Desktop" FINAL_GAME/Cuboterra.exe
"$GODOT" --headless --main-pack "$PWD/FINAL_GAME/Cuboterra.exe" --script "$PWD/tools/check_release.gd"
echo "Pronto: FINAL_GAME/Cuboterra.exe"
