extends RefCounted
## Encontro e pórtico restaurado no lado livre do Jardim. Ambos usam o
## piso existente; não há escrita, geração, luz nova ou simulação de terreno.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Ritual = preload("res://scripts/voxel/odran_ritual_site.gd")

const PAD_RADIUS := 3
const RING_RADIUS := 2.65
const GAP_HALF_ANGLE := 0.59 # radianos
const HEADROOM := 3
const FLOOR_DROP := 15
# Evite o antigo altar oeste. Tente primeiro a ala leste, depois flancos.
const OFFSETS := [Vector2i(5, 0), Vector2i(0, -5), Vector2i(0, 5)]
const RESTORE_OFFSET := Vector2i.DOWN


## ring_origin é o pé do chefe e gap_axis é horizontal. O raio deixa
## toda a borda do quadrado livre, para trocar de abertura na segunda fase.
static func resolve(world: Node, garden: Dictionary) -> Dictionary:
    if not _valid(world, garden):
        return {}
    var hall: Vector3i = garden.center
    var xz := Vector2i(hall.x, hall.z)
    var bottom := maxi(3, hall.y - FLOOR_DROP - 1)
    var extent := Vector2i(PAD_RADIUS, PAD_RADIUS)
    var rite := Ritual.resolve(garden, world.get_block, world.is_simulation_active)
    for offset: Vector2i in OFFSETS:
        var pad := xz + offset
        var low := pad - extent
        var high := pad + extent
        var entry := pad + Vector2i.LEFT * (PAD_RADIUS + 1)
        var watch_low := low.min(entry)
        if _reserved(garden, rite, watch_low, high):
            continue
        if not _ready(world, watch_low, high):
            return {}
        var y := _floor_y(world, pad, hall.y, bottom)
        if y < 4 or not _flat(world, low, high, y):
            continue
        var approach_y := _step_out(world, entry, y)
        if approach_y < 0:
            continue

        var boss := _feet(pad, y)
        var attacks: Array[Vector3] = [_feet(pad + Vector2i.LEFT * 2, y), _feet(pad + Vector2i.RIGHT * 2, y)]
        var size := float(PAD_RADIUS * 2 + 1)
        var watch := _watch(watch_low, high, bottom, maxi(hall.y, y + HEADROOM - 1))
        if rite.has("watch"):
            # Uma alteração no outro altar pode transferir o rito para
            # a ala do duelo. O controlador revalida apenas nesses eventos.
            watch = watch.merge(rite.watch)
        return {
            "pedestal": _feet(pad + Vector2i.LEFT * PAD_RADIUS, y),
            "approach": _feet(entry, approach_y),
            "boss": boss,
            "bounds": AABB(Vector3(low.x, y - 0.25, low.y), Vector3(size, 4.0, size)),
            "watch": watch,
            "ring_origin": boss,
            "ring_radius": RING_RADIUS,
            "ring_range": RING_RADIUS,
            "gap_axis": Vector3.LEFT,
            "gap_half_angle": GAP_HALF_ANGLE,
            "attack_positions": attacks,
            "restore_position": _feet(pad + RESTORE_OFFSET, y),
        }
    return {}


## Depois da vitória, o pórtico pede só seu apoio local: área de 3×3 e
## três células de ar, que contêm 2,4 m de largura e 2,3 m de altura.
## Sem posição segura devolve apenas watch para reparar/recarregar depois.
static func restore_site(world: Node, garden: Dictionary) -> Dictionary:
    if not _valid(world, garden):
        return {}
    var hall: Vector3i = garden.center
    var xz := Vector2i(hall.x, hall.z)
    var bottom := maxi(3, hall.y - FLOOR_DROP - 1)
    var rite := Ritual.resolve(garden, world.get_block, world.is_simulation_active)
    var search := AABB()
    for offset: Vector2i in OFFSETS:
        var at := xz + offset + RESTORE_OFFSET
        var low := at - Vector2i.ONE
        var high := at + Vector2i.ONE
        var watch := _watch(low, high, bottom, hall.y + HEADROOM - 1)
        search = watch if search.size == Vector3.ZERO else search.merge(watch)
        if _reserved(garden, rite, low, high):
            continue
        if not _ready(world, low, high):
            return {"watch": search}
        var y := _floor_y(world, at, hall.y, bottom)
        if y >= 4 and _flat(world, low, high, y):
            return {"position": _feet(at, y), "watch": watch}
    return {"watch": search}


static func _valid(world: Node, garden: Dictionary) -> bool:
    if world == null or not garden.get("center") is Vector3i:
        return false
    var hall: Vector3i = garden.center
    return int(garden.get("radius", 0)) >= 12 and hall.y >= 6 and hall.y <= Chunk.HEIGHT - HEADROOM - 2


static func _reserved(garden: Dictionary, rite: Dictionary, low: Vector2i, high: Vector2i) -> bool:
    for site: Dictionary in garden.get("candidates", []):
        var cell: Vector3i = site.cell
        if _in_rect(cell, low, high):
            return true
    return rite.has("cell") and _in_rect(rite.cell, low, high)


static func _in_rect(cell: Vector3i, low: Vector2i, high: Vector2i) -> bool:
    return cell.x >= low.x and cell.x <= high.x and cell.z >= low.y and cell.z <= high.y


static func _watch(low: Vector2i, high: Vector2i, bottom: int, top: int) -> AABB:
    return AABB(Vector3(low.x, bottom, low.y), Vector3(high.x - low.x + 1, top - bottom + 1, high.y - low.y + 1))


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
