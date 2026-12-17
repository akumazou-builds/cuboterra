extends RefCounted
## Escolhe um patamar existente para Ferrúm. Só lê o trecho quando surge
## uma oportunidade de duelo; não altera terreno nem conserva estado.
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")

const PAD_RADIUS := 3
const IMPACT_RADIUS := 1.1
const HEADROOM := 3
const FLOOR_DROP := 12
const OFFSETS := [Vector2i.ZERO, Vector2i(4, 0), Vector2i(0, -4),
    Vector2i(-4, 0), Vector2i(0, 4)]
const BOSS := Vector2i(0, 2)
const PEDESTAL := Vector2i(-2, -PAD_RADIUS)
const ENTRY := PEDESTAL + Vector2i.UP
const EXIT := Vector2i(-PAD_RADIUS - 1, -2)
# Nenhum disco toca a faixa oeste (x=-3) ou o fundo diante dos pontos
# seguros. O altar fica a mais de um raio de todos os impactos.
const STRIKES := [Vector2i(1, -2), Vector2i(2, 1), Vector2i(-1, 1)]
const ATTACK_POSITIONS := [Vector2i(-3, 1), Vector2i(-1, 3)]


## Usa os voxels de VoxelWorld no momento da entrada, clique ou mudança da
## área. Retorna {} quando ainda está carregando ou não há área segura.
## Posições são os pés no centro da célula; raio é o de cada impacto.
static func resolve(world: Node, ferruginosa_plan: Dictionary) -> Dictionary:
    if world == null or not ferruginosa_plan.get("center") is Vector3i:
        return {}
    var hall: Vector3i = ferruginosa_plan.center
    if int(ferruginosa_plan.get("radius", 0)) < 9 or hall.y < 6 or hall.y > Chunk.HEIGHT - HEADROOM - 2:
        return {}

    var middle := Vector2i(hall.x, hall.z)
    var bottom := maxi(3, hall.y - FLOOR_DROP - 1)
    for offset: Vector2i in OFFSETS:
        var pad := middle + offset
        var low := pad - Vector2i(PAD_RADIUS, PAD_RADIUS)
        var high := pad + Vector2i(PAD_RADIUS, PAD_RADIUS)
        # Entrada ao norte e saída oeste: toda célula consultada é pronta.
        var watch_low := low - Vector2i.ONE
        if not _ready(world, watch_low, high):
            return {}
        var feet_y := _floor_y(world, pad, hall.y, bottom)
        if feet_y < 4 or not _flat(world, low, high, feet_y):
            continue
        var entry_y := _step_out(world, pad + ENTRY, feet_y)
        if entry_y < 0 or _step_out(world, pad + EXIT, feet_y) < 0:
            continue

        var strikes: Array[Vector3] = []
        for point: Vector2i in STRIKES:
            strikes.append(_feet(pad + point, feet_y))
        var attacks: Array[Vector3] = []
        for point: Vector2i in ATTACK_POSITIONS:
            attacks.append(_feet(pad + point, feet_y))
        var size := float(PAD_RADIUS * 2 + 1)
        var watch_top := maxi(hall.y, feet_y + HEADROOM - 1)
        return {
            "boss": _feet(pad + BOSS, feet_y),
            "pedestal": _feet(pad + PEDESTAL, feet_y),
            "approach": _feet(pad + ENTRY, entry_y),
            "attack_positions": attacks,
            "bounds": AABB(Vector3(low.x, feet_y - 0.25, low.y), Vector3(size, 4.0, size)),
            "watch": AABB(Vector3(watch_low.x, bottom, watch_low.y),
                Vector3(high.x - watch_low.x + 1, watch_top - bottom + 1, high.y - watch_low.y + 1)),
            "strikes": strikes,
            "radius": IMPACT_RADIUS,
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
    # A folga de três voxels também serve ao corpo ainda à altura do
    # patamar antes de descer um degrau do lado externo.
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
