#!/usr/bin/env python3
"""Regressão curta da fase 5, offline, no Linux com a versão definida no projeto."""
from __future__ import annotations

import argparse
import os
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile

ROOT = Path(__file__).resolve().parents[1]
GATE = (
    "check_release", "check_block_ids", "check_dungeons", "check_cave_surface",
    "check_ferrum_furnaces_route", "check_odran_ritual_site", "check_swim",
    "check_phase5_second_seed",
)
FAULT = re.compile(rb"^(?:FAIL |SCRIPT ERROR:|ERROR:|WARNING:)", re.MULTILINE)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument("--godot", default="godot", help="Godot Standard oficial já instalado")
    ap.add_argument("--creative-count", type=int, help="Entradas públicas esperadas no Criativo")
    ap.add_argument("--recipe-count", type=int, help="Receitas estáticas esperadas")
    options = ap.parse_args()
    project = (ROOT / "project.godot").read_text(encoding="utf-8")
    phase7 = bool(re.search(r'^config/version="0\.1\.3\.[78]"$', project, re.M))
    creative_count = options.creative_count if options.creative_count is not None else (339 if phase7 else 303)
    recipe_count = options.recipe_count if options.recipe_count is not None else (228 if phase7 else 210)
    if not sys.platform.startswith("linux"):
        ap.error("Use Linux; a validação em janela no Windows tem checklist separado.")
    found = shutil.which(options.godot)
    if not found:
        ap.error("Executável Godot não encontrado.")
    godot = str(Path(found).resolve())
    version = subprocess.check_output([godot, "--version"], timeout=10, text=True).strip()
    engine_version = "4.8" if 'PackedStringArray("4.8", "GL Compatibility")' in project else "4.7.2"
    if not version.startswith(f"{engine_version}.stable.official."):
        ap.error(f"Godot Standard {engine_version} stable esperado, encontrado {version}.")

    logs = Path(tempfile.mkdtemp(prefix="cuboterra-phase5-gate.", dir="/tmp"))
    print(f"Gate da fase 5 · {version}\nLogs descartáveis: {logs}", flush=True)
    failed: list[str] = []

    def invoke(name: str, args: list[str], limit: int) -> bool:
        run_dir = logs / name
        run_dir.mkdir()
        env = dict(os.environ, XDG_DATA_HOME=str(run_dir / "data"),
                   XDG_CONFIG_HOME=str(run_dir / "config"))
        # Só o editor de importação toca o cache .godot do checkout.
        log = run_dir / "godot.log"
        status = -1
        with log.open("wb") as output:
            try:
                status = subprocess.run(
                    [godot, "--headless", "--path", str(ROOT), *args],
                    stdout=output, stderr=subprocess.STDOUT, env=env,
                    timeout=limit, check=False,
                ).returncode
            except subprocess.TimeoutExpired:
                print(f"{name}: tempo máximo de {limit}s excedido.", flush=True)
        data = log.read_bytes()
        n = len(re.findall(rb"^PASS ", data, re.MULTILINE))
        ok = status == 0 and not FAULT.search(data)
        if name == "check_release":
            ok = ok and f"{creative_count} entradas no Criativo".encode() in data and b"0 falhas" in data
            ok = ok and f"Receitas estáticas testadas {recipe_count}".encode() in data
        detail = f" · {n} PASS explícitos" if n else ""
        print(f"{name}: {'PASS' if ok else 'FALHOU'}{detail} ({log})", flush=True)
        return ok

    if not invoke("import", ["--editor", "--import"], 90):
        return 1
    for name in GATE:
        if not invoke(name, ["--script", f"res://tools/{name}.gd"], 60):
            failed.append(name)
    print(f"Resultado: {len(GATE) - len(failed)}/{len(GATE)} suítes. "
          "Não mede janela, áudio audível, RAM ou FPS no i3.", flush=True)
    return int(bool(failed))


if __name__ == "__main__":
    raise SystemExit(main())
