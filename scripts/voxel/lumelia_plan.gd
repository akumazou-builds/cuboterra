extends RefCounted
## Lumélia é ambientação de baixa prioridade em galerias já existentes.
## Nenhuma escrita, luz simulada, geração nova ou estado do jogador.
const Network = preload("res://scripts/voxel/cave_network.gd")
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Lake = preload("res://scripts/voxel/silent_lake_plan.gd")
const Furnace = preload("res://scripts/voxel/earth_furnace_plan.gd")
const Garden = preload("res://scripts/voxel/petrified_garden_plan.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Ids = preload("res://scripts/core/ids.gd")

const STYLE_SALT := 0x4c554d45
const HALL_SALT := 6821
const RADIUS := 12
const KIND_COUNT := 3
const MAX_CHUNKS := 3
const MIN_SITES := 6
const MAX_SITES := 7
const OFFSETS := [Vector2i(-4, -3), Vector2i(-3, -5), Vector2i(3, -4), Vector2i(5, -3),
    Vector2i(4, 3), Vector2i(3, 5), Vector2i(-3, 4), Vector2i(-5, 3),
    Vector2i(6, 4), Vector2i(-6, -4)]


## skip_existing só serve após os seis temas anteriores rejeitarem a mesma
## região neste gerador. A Mina é testada inclusive nesse caminho rápido.
static func plan(generator, region: Vector2i, skip_existing: bool = false) -> Dictionary:
    if generator == null or generator.cave_layout not in [1, 2]:
        return {}
    var seed_value: int = generator.seed_value
    var style_seed := Network._mix(region.x, region.y, seed_value ^ STYLE_SALT)
    if (style_seed & 3) == 3 or Mine.has_mine(region.x, region.y, seed_value):
        return {}
    var center := Network.center(region.x, region.y, seed_value)
    var shape := Network._mix(region.x, region.y, seed_value ^ HALL_SALT)
    var rare := (shape & 7) == 0
    var width := (27 if rare else 13) + ((shape >> 4) % 10)
    var depth := (21 if rare else 10) + ((shape >> 9) % 11)
    var height := (10 if rare else 6) + ((shape >> 14) % 4)
    var roof: int = maxi(generator.SEA_LEVEL + 2, center.y + Network.ROOF + height)
    if generator.height_at(center.x, center.z) < roof:
        return {}
    if not skip_existing:
        if not Roots.plan(generator, region).is_empty() or not Rust.plan(generator, region, true).is_empty():
            return {}
        if not Crystal.plan(generator, region, true).is_empty() or not Lake.plan(generator, region).is_empty():
            return {}
        if not Furnace.plan(generator, region, true).is_empty() or not Garden.plan(generator, region, true).is_empty():
            return {}

    var candidates: Array[Dictionary] = []
    var quarter_turn := (style_seed >> 5) & 3
    for offset: Vector2i in OFFSETS:
        for _turn in quarter_turn:
            offset = Vector2i(-offset.y, offset.x)
        var dx := float(offset.x) / width
        var dz := float(offset.y) / depth
        var slice := 1.0 - dx * dx - dz * dz
        if slice <= 0.0:
            continue
        var span := floori(height * sqrt(slice))
        var feet_y := maxi(4, center.y - span)
        if feet_y < 5 or feet_y + 2 > center.y + span:
            continue
        var cell := Vector3i(center.x + offset.x, feet_y, center.z + offset.y)
        if generator.height_at(cell.x, cell.z) < roof:
            continue
        candidates.append({"cell": cell, "support": cell + Vector3i.DOWN})
    candidates = _bounded(candidates, style_seed)
    if candidates.size() < MIN_SITES:
        return {}
    return {"center": center, "radius": RADIUS, "style_seed": style_seed, "candidates": candidates}


static func _bounded(candidates: Array[Dictionary], style_seed: int) -> Array[Dictionary]:
    var order: Array[Vector2i] = []
    var by_chunk := {}
    for site: Dictionary in candidates:
        var cell: Vector3i = site.cell
        var key := Vector2i(cell.x >> 4, cell.z >> 4)
        if not by_chunk.has(key):
            order.append(key)
        by_chunk[key] = int(by_chunk.get(key, 0)) + 1

    var owners: Array[Vector2i] = []
    for _slot in mini(MAX_CHUNKS, order.size()):
        # Mais sítios primeiro; empates mantêm o primeiro offset válido.
        var largest: Vector2i = order[0]
        for key: Vector2i in order:
            if int(by_chunk[key]) > int(by_chunk[largest]):
                largest = key
        owners.append(largest)
        order.erase(largest)

    var selected: Array[Dictionary] = []
    for site: Dictionary in candidates:
        var cell: Vector3i = site.cell
        if Vector2i(cell.x >> 4, cell.z >> 4) not in owners:
            continue
        # Ciclo após o corte, para que a sétima marca seja a única repetição
        # que muda o peso da malha: no pior caso, 2 * 488 + 224 triângulos.
        site["kind"] = (style_seed + selected.size()) % KIND_COUNT
        selected.append(site)
        if selected.size() == MAX_SITES:
            break
    return selected


## Quatro voxels e uma consulta de simulação; sem buscar outro apoio se o
## previsto for minerado, ocupado ou inundado.
static func validate_site(world: Node, site: Dictionary) -> bool:
    if world == null or not site.get("cell") is Vector3i or not site.get("support") is Vector3i:
        return false
    var kind: Variant = site.get("kind")
    if not kind is int or kind < 0 or kind >= KIND_COUNT:
        return false
    var cell: Vector3i = site.cell
    var support: Vector3i = site.support
    if support != cell + Vector3i.DOWN or cell.y < 2 or cell.y >= Chunk.HEIGHT - 2:
        return false
    if not world.is_simulation_active(cell.x, cell.z):
        return false
    var floor_id: int = world.get_block(support.x, support.y, support.z)
    if floor_id not in Anchor.NATURAL_FLOORS or floor_id in [Ids.SAND, Ids.GRAVEL]:
        return false
    for rise in 3:
        if world.get_block(cell.x, cell.y + rise, cell.z) != Ids.AIR:
            return false
    return true
