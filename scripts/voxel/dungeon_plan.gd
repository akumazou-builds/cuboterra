extends RefCounted
## Mina do Sino Partido. A planta usa células XZ relativas à entrada.
## Somente links explícitos abrem corredores, mesmo em células vizinhas.
const ENTRY := 0
const GALLERY := 1
const KEY := 2
const ARENA := 3
const TREASURE := 4
const WORKSHOP := 5

# Vector3i(a, b, tipo) representa uma passagem nos dois sentidos.
const OPEN := 0
const GATE := 1       # exige a chave
const SEAL := 2       # abre com a vitória
const SHORTCUT := 3   # retorno direto após a vitória
const STEPS := [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]


static func generate(world_seed: int, region: Vector2i) -> Dictionary:
    var rng := RandomNumberGenerator.new()
    rng.seed = hash([world_seed, region, 0x53494E4F])
    var turn := rng.randi_range(0, 3)
    var forward: Vector2i = STEPS[turn]
    var side: Vector2i = STEPS[(turn + (1 if rng.randi() & 1 else 3)) % 4]
    var span := rng.randi_range(1, 2)
    var cells: Array[Vector2i] = []
    var roles := PackedInt32Array()
    var links: Array[Vector3i] = []
    # A volta em U garante que o retorno fique a um corredor da entrada.
    for i in range(span + 1):
        cells.append(forward * i)
        roles.append(GALLERY)
    for i in range(span, -1, -1):
        cells.append(forward * i + side)
        roles.append(GALLERY)
    var arena := cells.size() - 2
    roles[0] = ENTRY
    roles[arena] = ARENA
    roles[arena + 1] = TREASURE
    for i in range(1, arena):
        links.append(Vector3i(i - 1, i, OPEN))
    links.append(Vector3i(arena - 1, arena, GATE))
    links.append(Vector3i(arena, arena + 1, SEAL))
    links.append(Vector3i(arena + 1, 0, SHORTCUT))

    # Ramais livres da galeria. Escolher sem reposição evita colisões e
    # dispensa tentativas de geração até nos mapas com cinco salas.
    var branches: Array[Vector3i] = []
    for i in range(1, arena):
        for step in STEPS:
            var cell: Vector2i = cells[i] + step
            if not cells.has(cell):
                branches.append(Vector3i(cell.x, cell.y, i))
    var count := rng.randi_range(1, 2)
    for i in count:
        var branch: Vector3i = branches.pop_at(rng.randi_range(0, branches.size() - 1))
        links.append(Vector3i(branch.z, cells.size(), OPEN))
        cells.append(Vector2i(branch.x, branch.y))
        roles.append(KEY if i == 0 else WORKSHOP)
    return {"cells": cells, "roles": roles, "links": links}


static func _reachable(links: Array, max_kind: int) -> int:
    # No máximo oito salas. Cada bit novo representa uma sala visitada.
    var visited := 1
    var previous := 0
    while previous != visited:
        previous = visited
        for edge: Vector3i in links:
            if edge.z <= max_kind:
                var pair := (1 << edge.x) | (1 << edge.y)
                if visited & pair:
                    visited |= pair
    return visited


static func validate(plan: Dictionary) -> bool:
    if not plan.get("cells") is Array or not plan.get("roles") is PackedInt32Array or not plan.get("links") is Array:
        return false
    var cells: Array = plan.cells
    var roles: PackedInt32Array = plan.roles
    var links: Array = plan.links
    var n := cells.size()
    if n < 5 or n > 8 or roles.size() != n or links.size() != n:
        return false
    if cells[0] != Vector2i.ZERO or roles[0] != ENTRY or not roles.has(GALLERY) or roles.count(WORKSHOP) > 1:
        return false
    for role in [ENTRY, KEY, ARENA, TREASURE]:
        if roles.count(role) != 1:
            return false
    for i in n:
        if not cells[i] is Vector2i or cells.find(cells[i]) != i or roles[i] < ENTRY or roles[i] > WORKSHOP:
            return false
    var arena := roles.find(ARENA)
    var treasure := roles.find(TREASURE)
    var pairs := {}
    var counts := [0, 0, 0, 0]
    for edge in links:
        if not edge is Vector3i:
            return false
        var a: int = edge.x
        var b: int = edge.y
        var kind: int = edge.z
        if a < 0 or b < 0 or a >= n or b >= n or kind < OPEN or kind > SHORTCUT:
            return false
        var delta: Vector2i = cells[a] - cells[b]
        var pair := (1 << a) | (1 << b)
        if not STEPS.has(delta) or pairs.has(pair):
            return false
        pairs[pair] = true
        counts[kind] += 1
        if kind == GATE and a != arena and b != arena:
            return false
        if kind == SEAL and pair != ((1 << arena) | (1 << treasure)):
            return false
        if kind == SHORTCUT and pair != ((1 << treasure) | 1):
            return false
    if counts[GATE] != 1 or counts[SEAL] != 1 or counts[SHORTCUT] != 1:
        return false
    var all_rooms := (1 << n) - 1
    var before_victory := all_rooms ^ (1 << treasure)
    return (_reachable(links, OPEN) == (before_victory ^ (1 << arena))
        and _reachable(links, GATE) == before_victory
        and _reachable(links, SEAL) == all_rooms)
