extends RefCounted
## Ardelume usa um piso natural das Fornalhas. Nada é escrito nem criado
## na caverna; a frente de calor é uma mecânica visual do encontro.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")

const PAD_RADIUS := 3
const PAD_OFFSET := 7
const HEADROOM := 3
const FLOOR_DROP := 13
const FAN_RANGE := 5.65
const FAN_HALF_ANGLE := 0.44 # radianos
# Prefira a extremidade da galeria oeste. Os outros flancos são alternativas
# determinísticas quando a área à frente está quebrada, alagada ou irregular.
const DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


## Só consulta voxels de chunks em simulação. fan_origin usa o mesmo pé
## do chefe, fan_axis é unitário e horizontal; fan_half_angle em radianos.
## O quadrado inteiro tem chão seco e folga, incluindo o setor e seus escapes.
static func resolve(world: Node, furnace_plan: Dictionary) -> Dictionary:
    if world == null or not furnace_plan.get("center") is Vector3i:
        return {}
    var hall: Vector3i = furnace_plan.center
    if int(furnace_plan.get("radius", 0)) < 11 or hall.y < 6 or hall.y > Chunk.HEIGHT - HEADROOM - 2:
        return {}
    var xz := Vector2i(hall.x, hall.z)
    var bottom := maxi(3, hall.y - FLOOR_DROP - 1)
    var extent := Vector2i(PAD_RADIUS, PAD_RADIUS)
    for axis: Vector2i in DIRECTIONS:
        var side := Vector2i(-axis.y, axis.x)
        var pad := xz + axis * PAD_OFFSET
        var low := pad - extent
        var high := pad + extent
        var entrance := pad + axis * (PAD_RADIUS + 1) + side * 2
        var escape := pad + axis * (PAD_RADIUS + 1) - side * 2
        var watch_low := low.min(entrance).min(escape)
        var watch_high := high.max(entrance).max(escape)
        if not _ready(world, watch_low, watch_high):
            return {}
        var y := _floor_y(world, pad, hall.y, bottom)
        if y < 4 or not _flat(world, low, high, y):
            continue
        var approach_y := _step_out(world, entrance, y)
        var escape_y := _step_out(world, escape, y)
        if approach_y < 0 or escape_y < 0:
            continue

        var boss := _feet(pad - axis * PAD_RADIUS, y)
        var attack_positions: Array[Vector3] = [
            _feet(pad - axis * 2 + side * 2, y),
            _feet(pad - axis * 2 - side * 2, y),
        ]
        var approach := _feet(entrance, approach_y)
        var exit_positions: Array[Vector3] = [approach, _feet(escape, escape_y)]
        var size := float(PAD_RADIUS * 2 + 1)
        var watch_top := maxi(hall.y, y + HEADROOM - 1)
        return {
            "pedestal": _feet(pad + axis * PAD_RADIUS + side * 2, y),
            "boss": boss,
            "approach": approach,
            "bounds": AABB(Vector3(low.x, y - 0.25, low.y), Vector3(size, 4, size)),
            "watch": AABB(Vector3(watch_low.x, bottom, watch_low.y),
                Vector3(watch_high.x - watch_low.x + 1, watch_top - bottom + 1, watch_high.y - watch_low.y + 1)),
            "fan_origin": boss,
            "fan_axis": Vector3(axis.x, 0, axis.y),
            "fan_range": FAN_RANGE,
            "fan_half_angle": FAN_HALF_ANGLE,
            "half_angle": FAN_HALF_ANGLE,
            "attack_positions": attack_positions,
            "exit_positions": exit_positions,
        }
    return {}


static func _ready(world: Node, low: Vector2i, high: Vector2i) -> bool:
    for z in range(low.y >> 4, (high.y >> 4) + 1):
        for x in range(low.x >> 4, (high.x >> 4) + 1):
            if not world.is_simulation_active(x << 4, z << 4):
                return false
    return true


static func _floor_y(world: Node, at: Vector2i, top: int, bottom: int) -> int:
    for y in range(top, bottom - 1, -1):
        var id: int = world.get_block(at.x, y, at.y)
        if id == Ids.AIR:
            continue
        if y == top or not _firm(id):
            return -1
        return y + 1
    return -1


static func _flat(world: Node, low: Vector2i, high: Vector2i, y: int) -> bool:
    for z in range(low.y, high.y + 1):
        for x in range(low.x, high.x + 1):
            if not _dry(world, Vector2i(x, z), y):
                return false
    return true


static func _step_out(world: Node, at: Vector2i, y: int) -> int:
    if _dry(world, at, y):
        return y
    # A mesma folga também permite passar com o corpo ainda na altura do
    # patamar antes da queda de um bloco, se houver.
    return y - 1 if _dry(world, at, y - 1) else -1


static func _dry(world: Node, at: Vector2i, y: int) -> bool:
    if not _firm(world.get_block(at.x, y - 1, at.y)):
        return false
    for dy in HEADROOM:
        if world.get_block(at.x, y + dy, at.y) != Ids.AIR:
            return false
    return true


static func _firm(id: int) -> bool:
    return id in Anchor.NATURAL_FLOORS and id not in [Ids.SAND, Ids.GRAVEL]


static func _feet(cell: Vector2i, y: int) -> Vector3:
    return Vector3(cell.x + 0.5, y, cell.y + 0.5)
