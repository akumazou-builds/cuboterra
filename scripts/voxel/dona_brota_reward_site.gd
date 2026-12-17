extends RefCounted
## Deriva onde oferecer a recompensa em uma Gruta já encontrada, sem
## recalcular o duelo. Nada é criado no terreno, nem salvo ou sondado por quadro.
const Arena = preload("res://scripts/voxel/dona_brota_arena.gd")
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")

const UNSAFE := -1
const NOT_READY := -2
const OFFSETS := [
    Arena.PEDESTAL_OFFSET, Arena.PEDESTAL_OFFSET + Vector2i.RIGHT,
    Arena.PEDESTAL_OFFSET + Vector2i.LEFT, Arena.PEDESTAL_OFFSET + Vector2i.UP,
    Vector2i(1, 3), Vector2i(-1, 3), Vector2i(1, 2), Vector2i(1, 0),
    Vector2i(2, -2), Vector2i(3, -3), Arena.START_OFFSET,
]
# Para o jogador já estar no caminho da chegada, tente primeiro o lado norte.
const APPROACHES := [Vector2i.UP, Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN]


## block_at(x,y,z) lê voxels atuais e is_active(x,z) confirma simulação.
## Devolve {cell, approach, watch}, com as duas posições aos pés. AABBs usam
## células inteiras (limite superior exclusivo). Sem apoio/coluna ativa,
## devolve só {watch}, permitindo reavaliação por eventos do próprio trecho.
static func resolve(plan: Dictionary, block_at: Callable, is_active: Callable) -> Dictionary:
    if not plan.get("center") is Vector3i or int(plan.get("radius", 0)) < 7:
        return {}
    if not block_at.is_valid() or not is_active.is_valid():
        return {}
    var center: Vector3i = plan.center
    if center.y < 6 or center.y >= Chunk.HEIGHT - 2:
        return {}
    var top := center.y
    var bottom := maxi(3, center.y - Arena.MAX_FLOOR_DROP - 1)
    # Contém as sondas possíveis (candidatos + vizinho cardinal e altura da
    # cabeça) inclusive quando não há ponto válido no momento.
    var low := Vector3i(center.x - 2, bottom, center.z + Arena.START_OFFSET.y - 1)
    var high := Vector3i(center.x + Arena.START_OFFSET.x + 1, top + 1,
        center.z + Arena.PEDESTAL_OFFSET.y + 1)
    var result := {"watch": AABB(Vector3(low), Vector3(high - low + Vector3i.ONE))}
    var floors := {}
    for offset: Vector2i in OFFSETS:
        var at := Vector2i(center.x, center.z) + offset
        var feet_y := _floor_at(at, top, bottom, block_at, is_active, floors)
        if feet_y == NOT_READY:
            return result
        if feet_y == UNSAFE:
            continue
        var loading_neighbor := false
        for direction: Vector2i in APPROACHES:
            var next := at + direction
            var next_y := _floor_at(next, top, bottom, block_at, is_active, floors)
            if next_y == feet_y:
                # Mesmo nível: descartar o fundo de uma cova de um bloco
                # criada ao minerar o apoio, sem obrigar o jogador a saltar.
                result["cell"] = Vector3i(at.x, feet_y, at.y)
                result["approach"] = Vector3i(next.x, next_y, next.y)
                return result
            loading_neighbor = loading_neighbor or next_y == NOT_READY
        if loading_neighbor:
            return result
    return result


static func _floor_at(at: Vector2i, top: int, bottom: int, block_at: Callable,
        is_active: Callable, floors: Dictionary) -> int:
    if not floors.has(at):
        floors[at] = _read_floor(at, top, bottom, block_at) if is_active.call(at.x, at.y) else NOT_READY
    return floors[at]


static func _read_floor(at: Vector2i, top: int, bottom: int, block_at: Callable) -> int:
    for y in range(top, bottom - 1, -1):
        var id: int = block_at.call(at.x, y, at.y)
        if id == Ids.AIR:
            continue
        if id < 0:
            return NOT_READY
        # Primeira obstrução encerra a sonda: não atravessa água nem guardas
        # construídas para transformar o piso atrás delas em suporte válido.
        if y == top or id not in Anchor.NATURAL_FLOORS or id in [Ids.SAND, Ids.GRAVEL]:
            return UNSAFE
        # Tudo acima até top já foi lido como ar; só falta uma leitura
        # se o chão acabou imediatamente abaixo do topo.
        if y == top - 1:
            var head: int = block_at.call(at.x, top + 1, at.y)
            if head != Ids.AIR:
                return NOT_READY if head < 0 else UNSAFE
        return y + 1
    return UNSAFE
