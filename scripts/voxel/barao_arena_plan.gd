extends RefCounted
## Verifica uma bacia carregada e escolhe um duelo transitável. Não gera
## terreno, não altera água, não conserva estado nem consulta por quadro.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Lake = preload("res://scripts/voxel/silent_lake_plan.gd")

const HALF_WIDTH := 0.55
const LANE_OFFSETS := [-1.0, 0.0, 1.0]


## Volta {} se não houver água original, bordas seguras ou chunks ativos.
## Eixo lane_axis é longitudinal, da nascente da onda para o fim. AABB watch
## cobre piso, água, altura livre e os primeiros passos secos de egresso.
static func resolve(world: Node, lake_plan: Dictionary) -> Dictionary:
    if world == null or not lake_plan.get("lake_center") is Vector3i or not lake_plan.get("_u") is Vector2i:
        return {}
    var center: Vector3i = lake_plan.lake_center
    var along2: Vector2i = lake_plan._u
    if absi(along2.x) + absi(along2.y) != 1 or center.y < 7 or center.y > 124:
        return {}
    if int(lake_plan.get("water_y", -1)) != center.y - 1:
        return {}

    var along := Vector3i(along2.x, 0, along2.y)
    var cross := Vector3i(-along.z, 0, along.x)
    var extent := along.abs() * Lake.HALF.x + cross.abs() * Lake.HALF.y
    var outside := extent + Vector3i(1, 0, 1)
    if not _ready(world, center - outside, center + outside):
        return {}

    var boss := center + along * Lake.HALF.x
    var dock := center - along * Lake.HALF.x
    if not _dry_pad(world, boss, 3) or not _can_step_out(world, boss + along):
        return {}
    # Do lado do chefe há espaço para acertá-lo sem atravessar seu corpo.
    if not _dry_pad(world, boss - cross) or not _dry_pad(world, boss + cross):
        return {}

    var pedestal := dock + cross
    if not _dry_pad(world, pedestal) or not _dock_exit(world, pedestal, -along, cross):
        pedestal = dock - cross
        if not _dry_pad(world, pedestal) or not _dock_exit(world, pedestal, -along, -cross):
            return {}

    # Dois patamares laterais permitem abandonar a onda sem subir no chefe
    # ou recuar para a mesma passagem pela qual se entrou.
    for side: Vector3i in [-cross, cross]:
        var bank := center - along * 2 + side * Lake.HALF.y
        if not _dry_pad(world, bank) or not _can_step_out(world, bank + side):
            return {}
    if not _wet_basin(world, center, along, cross):
        return {}

    var min_duel := Vector3(center - extent) - Vector3(0.0, 2.25, 0.0)
    var width_duel := Vector3(extent * 2 + Vector3i.ONE)
    width_duel.y = 5.0
    var min_watch := center - outside - Vector3i.UP * 3
    var width_watch := outside * 2 + Vector3i(1, 6, 1)
    return {
        "pedestal": _at_feet(pedestal),
        "boss": _at_feet(boss),
        "bounds": AABB(min_duel, width_duel),
        "watch": AABB(Vector3(min_watch), Vector3(width_watch)),
        "wave_from": _at_feet(center + along * 3),
        "wave_to": _at_feet(center - along * 3),
        "lane_axis": Vector3(-along),
        "half_width": HALF_WIDTH,
        "lane_offsets": LANE_OFFSETS.duplicate(),
    }


static func _ready(world: Node, low: Vector3i, high: Vector3i) -> bool:
    for z in range(low.z >> 4, (high.z >> 4) + 1):
        for x in range(low.x >> 4, (high.x >> 4) + 1):
            if not world.is_simulation_active(x << 4, z << 4):
                return false
    return true


static func _wet_basin(world: Node, center: Vector3i, along: Vector3i, cross: Vector3i) -> bool:
    for a in range(-3, 4):
        for b in range(-2, 3):
            var offset := Vector2i(a, b)
            if not Lake._is_basin(offset):
                continue
            var cell := center + along * a + cross * b
            if _block(world, cell - Vector3i.UP) != Ids.WATER or _block(world, cell - Vector3i.UP * 2) != Ids.WATER:
                return false
            if not _firm(_block(world, cell - Vector3i.UP * 3)):
                return false
            if _block(world, cell) != Ids.AIR or _block(world, cell + Vector3i.UP) != Ids.AIR:
                return false
    return true


static func _dock_exit(world: Node, dock: Vector3i, outward: Vector3i, lateral: Vector3i) -> bool:
    if _can_step_out(world, dock + outward):
        return true
    return _dry_pad(world, dock + lateral) and _can_step_out(world, dock + lateral + outward)


static func _can_step_out(world: Node, dry_cell: Vector3i) -> bool:
    return _dry_pad(world, dry_cell) or _dry_pad(world, dry_cell - Vector3i.UP, 3)


static func _dry_pad(world: Node, cell: Vector3i, headroom: int = 2) -> bool:
    if not _firm(_block(world, cell - Vector3i.UP)):
        return false
    for y in headroom:
        if _block(world, cell + Vector3i.UP * y) != Ids.AIR:
            return false
    return true


static func _firm(id: int) -> bool:
    return id in Anchor.NATURAL_FLOORS and id not in [Ids.SAND, Ids.GRAVEL]


static func _block(world: Node, cell: Vector3i) -> int:
    return world.get_block(cell.x, cell.y, cell.z)


static func _at_feet(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.0, 0.5)
