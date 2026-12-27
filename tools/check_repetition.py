"""Localiza trechos contíguos iguais em arquivos distintos. Não estima custo de execução."""
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
WINDOW = 8


def scan(directory, extension, comments):
    paths = sorted((ROOT / directory).rglob("*." + extension))
    windows = defaultdict(list)
    total = 0
    for path in paths:
        lines = path.read_text(encoding="utf-8-sig").splitlines()
        total += len(lines)
        code = [line.strip() for line in lines if line.strip() and not line.lstrip().startswith(comments)]
        for start in range(len(code) - WINDOW + 1):
            windows[tuple(code[start:start + WINDOW])].append((path, start))
    marked = set()
    for locations in windows.values():
        if len({path for path, _ in locations}) > 1:
            for path, start in locations:
                marked.update((path, start + offset) for offset in range(WINDOW))
    counts = Counter(path for path, _ in marked)
    print(f"{directory}: {len(paths)} arquivos, {total} linhas, {len(marked)} marcadas em {len(counts)} arquivos")
    for path in sorted(counts, key=lambda p: (-counts[p], p)):
        print(f"{counts[path]:4} {path.relative_to(ROOT).as_posix()}")


if __name__ == "__main__":
    scan("scripts", "gd", ("#", "//"))
    scan("web/src", "js", ("#", "//"))
