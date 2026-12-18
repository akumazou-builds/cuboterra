#!/usr/bin/env bash
# Godot Standard 4.7.2. Dois processos reais, sem tocar perfis/saves do usuário.
# Uso: GODOT=/caminho/para/godot tools/check_lan_loopback.sh
set -euo pipefail
project="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)"
godot="${GODOT:-godot}"
run="$(mktemp -d /tmp/cuboterra-lan-qa.XXXXXX)"
host_pid=""
guest_pid=""
cleanup() {
  for pid in "$host_pid" "$guest_pid"; do
    if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null || true; fi
  done
}
trap cleanup EXIT
echo "EVIDÊNCIA $run"
mkdir -p "$run"/{host,guest}/{data,config}
port="$(python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET,socket.SOCK_DGRAM) as s:
    s.bind(('127.0.0.1',0))
    print(s.getsockname()[1])
PY
)"
echo "$port" >"$run/port.txt"

start_role() {
  local who="$1"
  XDG_DATA_HOME="$run/$who/data" XDG_CONFIG_HOME="$run/$who/config" timeout 145 \
    "$godot" --headless --path "$project" --script res://tools/check_lan_world.gd \
    -- "$who" "$port" "$run" >"$run/$who/play.log" 2>&1 &
  role_pid="$!"
}
start_role host
host_pid="$role_pid"
start_role guest
guest_pid="$role_pid"
for i in $(seq 1 130); do
  if [ -f "$run/host.fixture" ] && [ -f "$run/guest.fixture" ]; then break; fi
  if ! kill -0 "$host_pid" 2>/dev/null || ! kill -0 "$guest_pid" 2>/dev/null; then break; fi
  sleep .25
done
if [ ! -s "$run/host.fixture" ] || [ ! -s "$run/guest.fixture" ]; then
  echo "FAIL preparação dos dois mundos testemunha"
  cat "$run"/{host,guest}/play.log
  exit 1
fi

snapshots() {
  python3 - "$run" "$1" <<'PY'
from pathlib import Path
import hashlib
import json
import sys

root=Path(sys.argv[1]).resolve()
stage=sys.argv[2]
for role in ("host","guest"):
    path=Path(json.loads((root/(role+".fixture")).read_text())["normal_path"]).resolve()
    assert path.is_relative_to(root/role/"data")
    assert path.parent.name=="worlds"
    assert {p.name for p in path.parent.iterdir() if p.is_dir()}=={path.name}, f"Outros mundos entraram em {role}/worlds"
    files={str(f.relative_to(path)):hashlib.sha256(f.read_bytes()).hexdigest()
           for f in sorted(path.rglob("*")) if f.is_file()}
    assert "world.json" in files and "world.json.bak" in files and "entities.json" in files
    assert len([f for f in files if f.endswith(".chk")])==1
    if stage=="before":
        (root/role/"normal.before.json").write_text(json.dumps(files,indent=2)+"\n")
    else:
        before=json.loads((root/role/"normal.before.json").read_text())
        (root/role/"normal.after.json").write_text(json.dumps(files,indent=2)+"\n")
        assert files==before, f"Save normal alterado em {role}: orig={before} novo={files}"
        print(f"PASS {role}: {len(files)} arquivos do save normal idênticos byte a byte")
assert root.joinpath("host.fixture").read_bytes()!=root.joinpath("guest.fixture").read_bytes()
PY
}

snapshots before
touch "$run/launch"
host_exit=0
guest_exit=0
wait "$host_pid" || host_exit=$?
host_pid=""
wait "$guest_pid" || guest_exit=$?
guest_pid=""
printf '%s\n' "$host_exit" >"$run/host/exit"
printf '%s\n' "$guest_exit" >"$run/guest/exit"
cat "$run"/{host,guest}/play.log
snapshots after
if [ "$host_exit" -ne 0 ] || [ "$guest_exit" -ne 0 ] ||
   ! grep -q 'LAN RESULT host passou=true falhas=0' "$run/host/play.log" ||
   ! grep -q 'LAN RESULT guest passou=true falhas=0' "$run/guest/play.log" ||
   grep -qE '^(SCRIPT ERROR:|ERROR:|FAIL )' "$run"/{host,guest}/play.log; then
  echo "FAIL LAN real (host=$host_exit, convidado=$guest_exit). Evidências: $run"
  exit 1
fi
echo "PASS LAN real em dois processos, UDP 127.0.0.1; evidências: $run"
