#!/usr/bin/env bash
set -euo pipefail
umask 077
project="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)"
godot="${GODOT:-godot}"
run="$(mktemp -d /tmp/cuboterra-lan-admission.XXXXXX)"
pids=()
cleanup() {
  if [ "${#pids[@]}" -gt 0 ]; then kill "${pids[@]}" 2>/dev/null || true; fi
  rm -f -- "$run/source.invite" "$run/destination.invite" "$run/destination.unbound"
}
trap cleanup EXIT
port="$(python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
    listener.bind(("127.0.0.1", 0))
    print(listener.getsockname()[1])
PY
)"
other_port="$(python3 - <<'PORTPY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
    listener.bind(("127.0.0.1", 0))
    print(listener.getsockname()[1])
PORTPY
)"
test "$port" != "$other_port"
for role in source guest destination; do
  mkdir -p "$run/$role/data" "$run/$role/config"
  XDG_DATA_HOME="$run/$role/data" XDG_CONFIG_HOME="$run/$role/config" timeout 140 \
    "$godot" --headless --path "${RESERVATION_QA_PROJECT:-$project}" --script "$project/tools/check_lan_transfer_reservation.gd" \
    -- "$role" "$port" "$run" "$other_port" >"$run/$role.log" 2>&1 &
  pids+=("$!")
done
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
pids=()
cat "$run/source.log" "$run/guest.log" "$run/destination.log"
echo "LAN transfer reservation QA: $run"
exit "$status"
