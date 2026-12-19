#!/usr/bin/env bash
# Linux Godot 4.8: real TLS loopback with two clients and one native journal write.
set -euo pipefail
umask 077
project="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)"
godot="${GODOT:-godot}"
run="$(mktemp -d /tmp/cuboterra-lan-stop.XXXXXX)"
pids=()
cleanup() {
  if [ "${#pids[@]}" -gt 0 ]; then kill "${pids[@]}" 2>/dev/null || true; fi
  rm -f -- "$run"/{initial,reopen}.{a,b}
}
trap cleanup EXIT
port="$(python3 - <<'PY'
import socket
with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as listener:
    listener.bind(("127.0.0.1", 0))
    print(listener.getsockname()[1])
PY
)"
python3 - "$run" >"$run/checkpoint.log" 2>&1 <<'PY' &
import ctypes
import os
from pathlib import Path
import select
import struct
import sys
import time
run = Path(sys.argv[1])
deadline = time.monotonic() + 75
def wait_path(name):
    while time.monotonic() < deadline and not (run / "failed").exists():
        if (run / name).exists():
            return True
        time.sleep(.02)
    return False
if not wait_path("watch_request"):
    sys.exit("FAIL watcher never requested")
journals = list((run / "host" / "data").rglob("lan_edits.bin"))
if len(journals) != 1:
    sys.exit("FAIL expected exactly one isolated LAN journal")
libc = ctypes.CDLL(None, use_errno=True)
fd = libc.inotify_init1(os.O_NONBLOCK)
if fd < 0 or libc.inotify_add_watch(fd, os.fsencode(journals[0].parent), 0x80) < 0:
    sys.exit("FAIL could not monitor atomic journal rename")
(run / "watch_ready").touch()
count = 0
header = struct.Struct("iIII")
while time.monotonic() < deadline and not (run / "failed").exists():
    ready, _, _ = select.select([fd], [], [], .05)
    if ready:
        data = os.read(fd, 8192)
        cursor = 0
        while cursor < len(data):
            _, mask, _, length = header.unpack_from(data, cursor)
            cursor += header.size
            name = data[cursor:cursor + length].split(b"\0")[0]
            cursor += length
            count += int(bool(mask & 0x80) and name == b"lan_edits.bin")
    if (run / "checkpoint_done").exists() and not select.select([fd], [], [], 0)[0]:
        print(("PASS" if count == 1 else "FAIL") + f" atomic journal commits during stop: {count}")
        sys.exit(int(count != 1))
sys.exit("FAIL timeout observing stop checkpoint")
PY
pids+=("$!")
for role in host a b; do
  mkdir -p "$run/$role/data" "$run/$role/config"
  XDG_DATA_HOME="$run/$role/data" XDG_CONFIG_HOME="$run/$role/config" timeout 100 \
    "$godot" --headless --path "$project" --script res://tools/check_command_lan_stop.gd \
    -- "$role" "$port" "$run" >"$run/$role.log" 2>&1 &
  pids+=("$!")
done
status=0
for pid in "${pids[@]}"; do wait "$pid" || status=1; done
pids=()
cat "$run/host.log" "$run/a.log" "$run/b.log" "$run/checkpoint.log"
echo "LAN stop QA: $run"
exit "$status"
