#!/bin/sh
# Gera FINAL_GAME/Cuboterra.exe (Windows 64 bits) a partir do Linux/macOS. Requer Godot 4.3+ e templates instalados.
# Uso: ./build_windows.sh /caminho/para/godot
GODOT="${1:-godot}"
cd "$(dirname "$0")" || exit 1
mkdir -p FINAL_GAME
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --export-release "Windows Desktop" FINAL_GAME/Cuboterra.exe && echo "Pronto: FINAL_GAME/Cuboterra.exe"
