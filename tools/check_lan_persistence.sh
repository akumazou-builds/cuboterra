#!/usr/bin/env bash
# Godot Standard 4.7.2, Linux. Ambas as rodadas usam a mesma rede loopback.
# Uso: GODOT=/caminho/godot tools/check_lan_persistence.sh
set -euo pipefail
umask 077
project="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)"
godot="${GODOT:-godot}"
run="$(mktemp -d /tmp/cuboterra-lan-persistence.XXXXXX)"
pids=()
cleanup() {
  if [ "${#pids[@]}" -gt 0 ]; then
    kill "${pids[@]}" 2>/dev/null || true
  fi
  # Evidências públicas não devem incluir credenciais, nem já expiradas.
  rm -f -- "$run/first.listening" "$run/restart.listening" "$run/restart.fresh_listening"
}
trap cleanup EXIT
printf 'EVIDÊNCIA %s\n' "$run"
mkdir -p "$run"/{host,guest,fresh}/{data,config}
for stage in first restart; do
  port="$(python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as s:
    s.bind(("127.0.0.1", 0))
    print(s.getsockname()[1])
PY
)"
  roles=(host guest)
  if [ "$stage" = restart ]; then roles+=(fresh); fi
  for role in "${roles[@]}"; do
    dir="$role"
    XDG_DATA_HOME="$run/$dir/data" XDG_CONFIG_HOME="$run/$dir/config" timeout 100 \
      "$godot" --headless --path "$project" --script res://tools/check_lan_persistence.gd \
      -- "$stage" "$role" "$port" "$run" >"$run/$stage.$role.log" 2>&1 &
    pids+=("$!")
  done
  status=0
  for pid in "${pids[@]}"; do wait "$pid" || status=1; done
  pids=()
  for role in "${roles[@]}"; do
    log="$run/$stage.$role.log"
    cat "$log"
    if ! grep -q "^LAN_PERSISTENCE_OK $stage/$role " "$log" \
        || grep -qE '^(SCRIPT ERROR:|ERROR:|FAIL )' "$log"; then status=1; fi
  done
  if [ "$status" -ne 0 ]; then
    printf 'FAIL %s: %s\n' "$stage" "$run"
    exit 1
  fi
done
printf 'PASS persistência LAN: duas rodadas TLS local, reinício e perfis distintos; %s\n' "$run"
