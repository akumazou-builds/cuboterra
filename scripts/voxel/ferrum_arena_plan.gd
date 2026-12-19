extends RefCounted
## Escolhe um patamar existente para Ferrúm. Só lê o trecho quando surge
## uma oportunidade de duelo; não altera terreno nem conserva estado.
const Ground = preload("res://scripts/voxel/arena_ground.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")

const PAD_RADIUS := 3
const IMPACT_RADIUS := 1.1
const HEADROOM := Ground.HEADROOM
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
        if not Ground.chunks_active(world, watch_low, high):
            return {}
        var feet_y := Ground.floor_y(world, pad, hall.y, bottom)
        if feet_y < 4 or not Ground.flat(world, low, high, feet_y):
            continue
        var entry_y := Ground.step_out(world, pad + ENTRY, feet_y)
        if entry_y < 0 or Ground.step_out(world, pad + EXIT, feet_y) < 0:
            continue

        var strikes: Array[Vector3] = []
        for point: Vector2i in STRIKES:
            strikes.append(Ground.feet(pad + point, feet_y))
        var attacks: Array[Vector3] = []
        for point: Vector2i in ATTACK_POSITIONS:
            attacks.append(Ground.feet(pad + point, feet_y))
        var size := float(PAD_RADIUS * 2 + 1)
        var watch_top := maxi(hall.y, feet_y + HEADROOM - 1)
        return {
            "boss": Ground.feet(pad + BOSS, feet_y),
            "pedestal": Ground.feet(pad + PEDESTAL, feet_y),
            "approach": Ground.feet(pad + ENTRY, entry_y),
            "attack_positions": attacks,
            "bounds": AABB(Vector3(low.x, feet_y - 0.25, low.y), Vector3(size, 4.0, size)),
            "watch": Ground.watch_box(watch_low, high, bottom, watch_top),
            "strikes": strikes,
            "radius": IMPACT_RADIUS,
        }
    return {}
