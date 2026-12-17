extends RefCounted
## Escolhe um dos patamares previstos para o ritual. Não grava e não
## procura em altura: minerar o apoio não move o ritual para o buraco.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")

const MAX_SITES := 8
const OPEN := 1
const UNSAFE := 0
const NOT_READY := -1
const APPROACHES := [Vector3i.LEFT, Vector3i.FORWARD, Vector3i.BACK, Vector3i.RIGHT]


## `is_active(x,z)` confirma que a coluna mundial está simulando;
## `block_at(x,y,z)` lê seu voxel atual. O altar tem três ares para a
## malha; a chegada oferece dois passos cardinais com dois ares cada,
## no mesmo nível e sem salto.
## `watch` cobre todas as dependências, incluindo os apoios, para atualizar
## por eventos de bloco e chunk. Células do AABB usam limite alto exclusivo.
static func resolve(plan: Dictionary, block_at: Callable, is_active: Callable) -> Dictionary:
    var proposed: Variant = plan.get("ritual_sites")
    if not proposed is Array or not block_at.is_valid() or not is_active.is_valid():
        return {}
    var sites: Array[Vector3i] = []
    for i in mini(proposed.size(), MAX_SITES):
        var candidate: Variant = proposed[i]
        if candidate is Vector3i and candidate.y > 0 and candidate.y < Chunk.HEIGHT - 2 and candidate not in sites:
            sites.append(candidate)
    if sites.is_empty():
        return {}

    var low := sites.front() as Vector3i
    var high := low
    for site in sites:
        low = low.min(site)
        high = high.max(site)
    low -= Vector3i(2, 1, 2)
    high += Vector3i(3, 3, 3)
    var result := {"watch": AABB(Vector3(low), Vector3(high - low))}
    var checks := {}
    for site in sites:
        var footing := _stance(site, block_at, is_active, checks)
        if footing == NOT_READY:
            return result
        if footing == UNSAFE:
            continue
        var crown: int = block_at.call(site.x, site.y + 2, site.z)
        if crown < 0:
            return result
        if crown != Ids.AIR:
            continue
        var pending := false
        for side: Vector3i in APPROACHES:
            var approach := site + side
            var entry := _stance(approach, block_at, is_active, checks)
            if entry != OPEN:
                pending = pending or entry == NOT_READY
                continue
            var exit_column := _stance(approach + side, block_at, is_active, checks)
            if exit_column == OPEN:
                result["cell"] = site
                result["approach"] = approach
                return result
            pending = pending or exit_column == NOT_READY
        # Não muda de pedestal só porque o chunk vizinho ainda está chegando.
        if pending:
            return result
    return result


static func _stance(cell: Vector3i, block_at: Callable, is_active: Callable, checks: Dictionary) -> int:
    if not checks.has(cell):
        checks[cell] = _read_stance(cell, block_at) if is_active.call(cell.x, cell.z) else NOT_READY
    return checks[cell]


static func _read_stance(cell: Vector3i, block_at: Callable) -> int:
    var floor_id: int = block_at.call(cell.x, cell.y - 1, cell.z)
    if floor_id < 0:
        return NOT_READY
    if floor_id not in Anchor.NATURAL_FLOORS or Chunk.falls(floor_id):
        return UNSAFE
    for dy in 2:
        var air: int = block_at.call(cell.x, cell.y + dy, cell.z)
        if air < 0:
            return NOT_READY
        if air != Ids.AIR:
            return UNSAFE
    return OPEN
