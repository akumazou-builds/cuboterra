extends RefCounted
## Sondas de terreno já carregado para as arenas. Os pares (x, z) e os
## intervalos de altura incluem os dois extremos, inclusive nas bordas de chunk.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Ids = preload("res://scripts/core/ids.gd")

const HEADROOM := 3


static func chunks_active(world: Node, low: Vector2i, high: Vector2i) -> bool:
    for z in range(low.y >> 4, (high.y >> 4) + 1):
        for x in range(low.x >> 4, (high.x >> 4) + 1):
            if not world.is_simulation_active(x << 4, z << 4):
                return false
    return true


## Usa o primeiro obstáculo, sem atravessar água ou terreno instável.
static func floor_y(world: Node, at: Vector2i, top: int, bottom: int) -> int:
    for y in range(top, bottom - 1, -1):
        var id: int = world.get_block(at.x, y, at.y)
        if id == Ids.AIR:
            continue
        if y == top or not firm(id):
            return -1
        return y + 1
    return -1


static func flat(world: Node, low: Vector2i, high: Vector2i, y: int) -> bool:
    for z in range(low.y, high.y + 1):
        for x in range(low.x, high.x + 1):
            if not dry(world, Vector2i(x, z), y):
                return false
    return true


static func step_out(world: Node, at: Vector2i, y: int) -> int:
    if dry(world, at, y):
        return y
    # A mesma folga também permite passar com o corpo ainda na altura do
    # patamar antes da queda de um bloco, se houver.
    return y - 1 if dry(world, at, y - 1) else -1


static func dry(world: Node, at: Vector2i, y: int, headroom: int = HEADROOM) -> bool:
    if not firm(world.get_block(at.x, y - 1, at.y)):
        return false
    for dy in headroom:
        if world.get_block(at.x, y + dy, at.y) != Ids.AIR:
            return false
    return true


static func firm(id: int) -> bool:
    return id in Anchor.NATURAL_FLOORS and id not in [Ids.SAND, Ids.GRAVEL]


static func feet(cell: Vector2i, y: int) -> Vector3:
    return Vector3(cell.x + 0.5, y, cell.y + 0.5)


static func watch_box(low: Vector2i, high: Vector2i, bottom: int, top: int) -> AABB:
    return AABB(Vector3(low.x, bottom, low.y), Vector3(high.x - low.x + 1, top - bottom + 1, high.y - low.y + 1))
