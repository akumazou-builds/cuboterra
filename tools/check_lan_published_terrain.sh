#!/usr/bin/env bash
set -euo pipefail
umask 077
project="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)"
godot="${GODOT:-godot}"
run="$(mktemp -d /tmp/cubo-lan-publish-qa.XXXXXX)"
pids=()
cleanup() {
    if [ "${#pids[@]}" -gt 0 ]; then kill "${pids[@]}" 2>/dev/null || true; fi
    rm -f -- "$run/"*.invite
}
trap cleanup EXIT
port="$(python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
    listener.bind(("127.0.0.1", 0))
    print(listener.getsockname()[1])
PY
)"
for role in host guest; do
    mkdir -p "$run/$role/data" "$run/$role/config"
    XDG_DATA_HOME="$run/$role/data" XDG_CONFIG_HOME="$run/$role/config" timeout 75 \
        "$godot" --headless --path "$project" --script res://tools/check_lan_published_terrain.gd \
        -- "$role" "$port" "$run" >"$run/$role.log" 2>&1 &
    pids+=("$!")
done
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
pids=()
cat "$run/host.log" "$run/guest.log"
echo "Published terrain transport QA: $run"
if grep -qE '^(ERROR:|SCRIPT ERROR:|LAN_PUBLISH FAIL)' "$run/host.log" "$run/guest.log"; then status=1; fi
exit "$status"
