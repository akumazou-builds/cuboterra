#!/usr/bin/env bash
# One real game-world host, no clients, in a disposable TLS loopback session.
set -euo pipefail
umask 077
project="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)"
godot="${GODOT:-godot}"
run="$(mktemp -d /tmp/cuboterra-lan-team-ui.XXXXXX)"
port="$(python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
    listener.bind(("127.0.0.1", 0))
    print(listener.getsockname()[1])
PY
)"
mkdir -p "$run/data" "$run/config"
status=0
XDG_DATA_HOME="$run/data" XDG_CONFIG_HOME="$run/config" timeout 60 \
  "$godot" --headless --path "$project" --script "$project/tools/check_command_lan_team_ui.gd" \
  -- "$port" >"$run/host.log" 2>&1 || status=$?
cat "$run/host.log"
echo "LAN team chat UI QA: $run"
exit "$status"
