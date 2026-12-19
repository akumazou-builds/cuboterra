#!/usr/bin/env bash
# Three processes on owned TLS loopback. Optional LAN_LEGACY_PROJECT points to a clean compatible v3 baseline.
set -euo pipefail
umask 077
project="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)"
godot="${GODOT:-godot}"
run="$(mktemp -d /tmp/cuboterra-lan-message.XXXXXX)"
pids=()
cleanup() {
  if [ "${#pids[@]}" -gt 0 ]; then kill "${pids[@]}" 2>/dev/null || true; fi
  rm -f -- "$run"/{a,b}.invite
}
trap cleanup EXIT
port="$(python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
    listener.bind(("127.0.0.1", 0))
    print(listener.getsockname()[1])
PY
)"
mode=new
[ -z "${LAN_LEGACY_PROJECT:-}" ] || mode=mixed
for role in host a b; do
  path="$project"
  if [ "$mode" = mixed ] && [ "$role" = b ]; then path="$LAN_LEGACY_PROJECT"; fi
  mkdir -p "$run/$role/data" "$run/$role/config"
  XDG_DATA_HOME="$run/$role/data" XDG_CONFIG_HOME="$run/$role/config" timeout 100 \
    "$godot" --headless --path "$path" --script "$project/tools/check_command_lan_message.gd" \
    -- "$role" "$port" "$run" "$mode" >"$run/$role.log" 2>&1 &
  pids+=("$!")
done
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
pids=()
cat "$run/host.log" "$run/a.log" "$run/b.log"
echo "LAN private-message QA: $run"
exit "$status"
