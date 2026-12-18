#!/usr/bin/env bash
# Teste Linux: um anfitrião e seis visitantes reais na mesma sessão local.
# Antes: importe o projeto. Defina OUT_DIR=$(mktemp -d /tmp/cuboterra-lan-seven.XXXXXX)
# e GODOT=/caminho/godot. SECURE_LAN=1 testa WSS. Rode "all" no mesmo loopback.
# Alternativa: "host" e "guest N" (1–6) em shells no mesmo loopback; depois "verify".
set -euo pipefail

usage() {
    printf '%s\n' 'Uso: [SECURE_LAN=1] OUT_DIR=/tmp/cuboterra-lan-seven.XXXXXX GODOT=/caminho/godot bash tools/check_lan_seven.sh all|host|guest 1..6|verify' >&2
    exit 2
}

[[ -n "${OUT_DIR:-}" && -d "$OUT_DIR" ]] || usage
run="$(CDPATH= cd -- "$OUT_DIR" && pwd -P)"
[[ "$run" =~ ^/tmp/cuboterra-lan-seven\.[a-zA-Z0-9]+$ ]] || usage
[[ $# -ge 1 ]] || usage
project="$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd -P)"
godot="${GODOT:-godot}"
roles=(host guest-1 guest-2 guest-3 guest-4 guest-5 guest-6)
export SECURE_LAN="${SECURE_LAN:-0}"
[[ "$SECURE_LAN" == 0 || "$SECURE_LAN" == 1 ]] || usage
if [[ "$SECURE_LAN" == 1 ]]; then
    [[ -O "$run" && "$(stat -c %a -- "$run")" == 700 ]] \
        || { echo "OUT_DIR para WSS precisa ser privado (0700) e pertencer ao usuário atual." >&2; exit 2; }
    umask 077
fi

verify() {
    local deadline=$((SECONDS + 330)) who missing failed=0 rc=99 engine=99
    while :; do
        missing=0
        for who in "${roles[@]}"; do [[ -s "$run/$who/exit" ]] || missing=$((missing + 1)); done
        [[ "$missing" -eq 0 || "$SECONDS" -ge "$deadline" ]] && break
        sleep 0.25
    done
    if [[ "$missing" -ne 0 ]]; then
        printf 'FAIL faltam %s resultados após o prazo: %s\n' "$missing" "$run" >&2
    fi
    for who in "${roles[@]}"; do
        rc=99
        engine=99
        [[ ! -s "$run/$who/exit" ]] || read -r rc < "$run/$who/exit"
        [[ ! -s "$run/$who/engine.exit" ]] || read -r engine < "$run/$who/engine.exit"
        if [[ "$rc" != 0 || "$engine" != 0 ]] \
            || ! grep -Eq "^LAN_SEVEN_OK $who( |$)" "$run/$who/play.log" \
            || grep -Eq '^(LAN_SEVEN_FAIL|SCRIPT ERROR:|ERROR:)' "$run/$who/play.log" \
            || ! cmp -s "$run/$who/normal.before.json" "$run/$who/normal.after.json"; then
            printf 'FAIL %s: exec=%s engine=%s; veja %s/%s/play.log\n' "$who" "$rc" "$engine" "$run" "$who" >&2
            failed=1
        else
            printf 'PASS %s: %s verificações de cena; save comum intacto\n' "$who" \
                "$(grep -c '^LAN_SEVEN_PASS ' "$run/$who/play.log" || true)"
        fi
    done
    [[ "$failed" == 0 ]] || return 1
    python3 - "$run" "$SECURE_LAN" <<'PY' || return 1
from decimal import Decimal
from pathlib import Path
import json
import sys

root = Path(sys.argv[1])
roles = ["host"] + [f"guest-{i}" for i in range(1, 7)]
starts = [Decimal((root / role / "started").read_text().strip()) for role in roles]
ends = [Decimal((root / role / "ended").read_text().strip()) for role in roles]
overlap = min(ends) - max(starts)
if overlap <= 0:
    raise SystemExit("FAIL não houve sobreposição dos sete processos de jogo")
print(f"PASS sete processos simultâneos por pelo menos {overlap:.2f} s")

if sys.argv[2] == "1":
    if list(root.glob("guest-*.invite*")):
        raise SystemExit("FAIL arquivos transitórios de convite ainda presentes")
    for role in roles:
        folder = root / role / "data" / "Cuboterra"
        lan_dir = folder / "lan_sandboxes"
        sandboxes = sorted(lan_dir.iterdir()) if lan_dir.is_dir() else []
        if (folder / "cbt2_trials").exists() or len(sandboxes) != (1 if role == "host" else 0):
            raise SystemExit(f"FAIL {role}: mundo LAN indevido para o papel")
        if role != "host":
            continue
        world = sandboxes[0]
        if not world.is_dir() or world.is_symlink():
            raise SystemExit("FAIL sandbox WSS do anfitrião inválido")
        if {p.name for p in world.iterdir()} != {"world.json", "world.json.bak", "chunks", "lan_edits.bin"}:
            raise SystemExit("FAIL host WSS gravou arquivos além da configuração e journal")
        raw = (world / "world.json").read_bytes()
        journal = world / "lan_edits.bin"
        data = json.loads(raw)
        if (raw != (world / "world.json.bak").read_bytes() or data["version"] != 3
                or data.get("lan_persistent") is not True or data.get("lan_sandbox") is not True
                or data.get("cbt2_trial", False) or data.get("chunk_format", 1) != 1
                or any((world / "chunks").iterdir()) or journal.stat().st_size <= 0):
            raise SystemExit("FAIL manifesto/journal ou proteção CBT do host WSS")
    print("PASS um journal no anfitrião; zero mundos de visitante e zero convites transitórios restantes")
    raise SystemExit(0)

terrain = set()
sandbox_ids = set()
layout_fields = ("seed", "version", "mode", "difficulty", "render_distance", "biome_scale",
                 "biome_layout", "cave_layout", "brocaco_layout", "silent_lakes_layout")
progress = {"player", "spawn", "statistics", "brocaco", "brocaco_keys", "dona_brota", "vitral",
            "barao", "ferrum", "ardelume", "odran_ritual", "odran_victory"}
for role in roles:
    folder = root / role / "data" / "Cuboterra"
    sandboxes = sorted((folder / "lan_sandboxes").iterdir())
    if (folder / "cbt2_trials").exists() or len(sandboxes) != (2 if role == "guest-6" else 1):
        raise SystemExit(f"FAIL {role}: contagem de sandboxes LAN/CBT2 incompatível após sair")
    for sandbox in sandboxes:
        if sandbox.name in sandbox_ids or not sandbox.is_dir() or sandbox.is_symlink():
            raise SystemExit(f"FAIL {role}: sandbox LAN duplicado ou inválido")
        sandbox_ids.add(sandbox.name)
        if {p.name for p in sandbox.iterdir()} != {"world.json", "world.json.bak", "chunks"}:
            raise SystemExit(f"FAIL {role}: save LAN gravou arquivos fora do manifesto inicial")
        raw = (sandbox / "world.json").read_bytes()
        if raw != (sandbox / "world.json.bak").read_bytes():
            raise SystemExit(f"FAIL {role}: manifesto e backup LAN divergentes")
        meta = json.loads(raw)
        if (meta.get("version") != 3 or meta.get("lan_sandbox") is not True
                or meta.get("cbt2_trial", False) or meta.get("chunk_format", 1) != 1
                or progress.intersection(meta) or any((sandbox / "chunks").iterdir())):
            raise SystemExit(f"FAIL {role}: sandbox LAN modificou formato, progresso ou chunks ao sair")
        terrain.add(tuple(meta[key] for key in layout_fields))
if len(terrain) != 1 or len(sandbox_ids) != 8:
    raise SystemExit("FAIL seed/layout do anfitrião divergiu ou sandbox de reentrada não foi isolado")
print("PASS 8 manifestos LAN (inclui reentrada) com backups; 0 chunks/entidades/progresso escritos e saves comuns intactos")
PY
    local protocol=UDP
    [[ "$SECURE_LAN" != 1 ]] || protocol=WSS
    printf 'PASS LAN real em sete processos, %s 127.0.0.1; evidências: %s\n' "$protocol" "$run"
}

if [[ "$1" == all ]]; then
    [[ $# == 1 ]] || usage
    [[ -z "$(find "$run" -mindepth 1 -maxdepth 1 -print -quit)" ]] \
        || { echo "OUT_DIR precisa estar vazio para a rodada completa." >&2; exit 2; }
    script="$project/tools/check_lan_seven.sh"
    export OUT_DIR="$run" GODOT="$godot"
    pids=()
    abort_all() {
        local pid
        for pid in $(jobs -pr); do kill "$pid" 2>/dev/null || true; done
        wait || true
    }
    trap 'abort_all; exit 130' INT
    trap 'abort_all; exit 143' TERM
    bash "$script" host &
    pids+=("$!")
    for slot in {1..6}; do
        bash "$script" guest "$slot" &
        pids+=("$!")
    done
    result=0
    verify || result=$?
    for pid in "${pids[@]}"; do wait "$pid" || result=1; done
    exit "$result"
elif [[ "$1" == verify ]]; then
    [[ $# == 1 ]] || usage
    verify
    exit
elif [[ "$1" == host ]]; then
    [[ $# == 1 ]] || usage
    role=host
elif [[ "$1" == guest && $# == 2 && "$2" =~ ^[1-6]$ ]]; then
    role="guest-$2"
else
    usage
fi

role_dir="$run/$role"
mkdir -- "$role_dir" || { echo "Perfil $role já existe; use outro OUT_DIR para outra rodada." >&2; exit 2; }
mkdir -- "$role_dir/data" "$role_dir/config"
child=''
cleanup() {
    local rc=$?
    if [[ -n "$child" ]]; then
        kill "$child" 2>/dev/null || true
        local engine_rc=0
        wait "$child" 2>/dev/null || engine_rc=$?
        printf '%s\n' "$engine_rc" > "$role_dir/engine.exit"
    fi
    if [[ -f "$role_dir/started" ]]; then
        date +%s.%N > "$role_dir/ended"
    fi
    if [[ "$SECURE_LAN" == 1 ]]; then
        if [[ "$role" == host ]]; then
            rm -f -- "$run"/guest-{1..6}.invite{,.tmp}
        else
            rm -f -- "$run/$role.invite" "$run/$role.invite.tmp"
        fi
    fi
    printf '%s\n' "$rc" > "$role_dir/exit.tmp"
    mv -- "$role_dir/exit.tmp" "$role_dir/exit"
    return "$rc"
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

if [[ "$role" == host ]]; then
    port="$(python3 - "$SECURE_LAN" <<'PY'
import socket
import sys
with socket.socket(socket.AF_INET, socket.SOCK_STREAM if sys.argv[1] == "1" else socket.SOCK_DGRAM) as s:
    s.bind(("127.0.0.1", 0))
    print(s.getsockname()[1])
PY
)"
    printf '%s\n' "$port" > "$role_dir/port"
    args=(host "$port")
else
    deadline=$((SECONDS + 90))
    while [[ ! -s "$run/host-listening" ]]; do
        if [[ "$SECONDS" -ge "$deadline" || -f "$run/host/exit" ]]; then
            echo "FAIL $role: anfitrião não confirmou escuta no prazo." >&2
            exit 1
        fi
        sleep 0.2
    done
    read -r port < "$run/host-listening"
    [[ "$port" =~ ^[1-9][0-9]{0,4}$ && "$port" -le 65535 ]] || exit 2
    args=(guest "$2" "$port")
fi

hash_witness() {
    python3 - "$run" "$role" "$1" <<'PY'
from pathlib import Path
import hashlib
import json
import struct
import sys

root, role, stage = Path(sys.argv[1]), sys.argv[2], sys.argv[3]
folder = root / role
fixture = json.loads((root / (role + ".fixture")).read_text(encoding="utf-8"))
world = Path(fixture["normal_path"])
data_root = folder / "data"
if (not world.is_absolute() or world.is_symlink() or not world.is_dir()
        or not world.resolve().is_relative_to(data_root.resolve()) or world.parent.name != "worlds"):
    raise SystemExit(f"FAIL {role}: testemunha fora do perfil descartável")
if {p.name for p in world.parent.iterdir() if p.is_dir()} != {world.name}:
    raise SystemExit(f"FAIL {role}: outro sandbox entrou no diretório worlds")
paths = sorted(world.rglob("*"))
if any(p.is_symlink() for p in paths):
    raise SystemExit(f"FAIL {role}: link em save-testemunha")
files = {p.relative_to(world).as_posix(): p for p in paths if p.is_file()}
chunks = [p for name, p in files.items() if name.startswith("chunks/") and name.endswith(".chk")]
if not {"world.json", "world.json.bak", "entities.json"} <= files.keys() or len(chunks) != 1:
    raise SystemExit(f"FAIL {role}: testemunha sem manifesto, backup, entidades ou chunk CBT1")
meta = json.loads(files["world.json"].read_text(encoding="utf-8"))
with chunks[0].open("rb") as chunk:
    header = chunk.read(4)
if (meta.get("version") != 3 or "lan_sandbox" in meta or "cbt2_trial" in meta
        or len(header) != 4 or struct.unpack("<I", header)[0] != 0x43425431):
    raise SystemExit(f"FAIL {role}: save-testemunha não é mundo comum v3/CBT1")
hashes = {name: hashlib.sha256(p.read_bytes()).hexdigest() for name, p in files.items()}
(folder / f"normal.{stage}.json").write_text(json.dumps(hashes, indent=2, sort_keys=True) + "\n")
if stage == "after" and (folder / "normal.before.json").read_bytes() != (folder / "normal.after.json").read_bytes():
    raise SystemExit(f"FAIL {role}: save-testemunha mudou")
PY
}

date +%s.%N > "$role_dir/started"
OUT_DIR="$run" XDG_DATA_HOME="$role_dir/data" XDG_CONFIG_HOME="$role_dir/config" \
    timeout --kill-after=5s 220s "$godot" --headless --max-fps 35 --path "$project" \
    --script res://tools/check_lan_seven.gd -- "${args[@]}" > "$role_dir/play.log" 2>&1 &
child=$!
deadline=$((SECONDS + 55))
while [[ ! -s "$run/$role.fixture" ]] && kill -0 "$child" 2>/dev/null && [[ "$SECONDS" -lt "$deadline" ]]; do
    sleep 0.2
done
if [[ ! -s "$run/$role.fixture" ]]; then
    echo "FAIL $role: não publicou a testemunha. Veja $role_dir/play.log." >&2
    if ! kill -0 "$child" 2>/dev/null; then
        rc=0
        wait "$child" || rc=$?
        child=''
        printf '%s\n' "$rc" > "$role_dir/engine.exit"
    fi
    exit 1
fi
hash_witness before
touch -- "$run/$role.launch"

if [[ "$role" == host ]]; then
    deadline=$((SECONDS + 25))
    while ! grep -Eq '^LAN_SEVEN_HOST_LISTENING( |$)' "$role_dir/play.log" && kill -0 "$child" 2>/dev/null \
            && [[ "$SECONDS" -lt "$deadline" ]]; do
        sleep 0.2
    done
    if grep -Eq '^LAN_SEVEN_HOST_LISTENING( |$)' "$role_dir/play.log"; then
        cp -- "$role_dir/port" "$run/host-listening.tmp"
        mv -- "$run/host-listening.tmp" "$run/host-listening"
        printf 'HOST LISTENING 127.0.0.1:%s\n' "$port"
    else
        echo "FAIL host: não confirmou escuta; veja $role_dir/play.log." >&2
    fi
fi

rc=0
wait "$child" || rc=$?
child=''
printf '%s\n' "$rc" > "$role_dir/engine.exit"
hash_witness after
if [[ "$rc" != 0 ]] || ! grep -Eq "^LAN_SEVEN_OK $role( |$)" "$role_dir/play.log"; then
    echo "FAIL $role: Godot retornou $rc; veja $role_dir/play.log." >&2
    exit 1
fi
echo "PASS $role: cena real validada e save comum idêntico; $role_dir/play.log"
