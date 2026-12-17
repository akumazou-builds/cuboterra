extends RefCounted
## Uma pequena bacia em salões selecionados, só no layout opt-in. Nenhum
## estado compartilhado entre workers; cada chunk faz o mesmo recorte local.
const Network = preload("res://scripts/voxel/cave_network.gd")
const Anchor = preload("res://scripts/voxel/root_grotto_anchor.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Ids = preload("res://scripts/core/ids.gd")

const STYLE_SALT := 0x4c41474f
const HALL_SALT := 6821
const RADIUS := 12
const HALF := Vector2i(4, 3)
const OFFSET := Vector2i(5, 4)
# As duas beiras menores e a saída lateral oeste ficam sem decoração.
const BANKS := [Vector2i(0, -3), Vector2i(2, -3),
    Vector2i(-2, 3), Vector2i(0, 3), Vector2i(2, 3)]


static func plan(generator, region: Vector2i) -> Dictionary:
    var bounds := _candidate(generator, region)
    return {} if bounds.is_empty() else _validate(generator, region, bounds)


## Para geração, faz a rejeição hash/retângulo antes de consultar bioma,
## altura de colunas ou qualquer outro tema.
static func plan_for_chunk(generator, x0: int, z0: int) -> Dictionary:
    var region := Vector2i(x0 >> 7, z0 >> 7)
    var bounds := _candidate(generator, region)
    if bounds.is_empty():
        return {}
    var low: Vector2i = bounds.min_xz
    var high: Vector2i = bounds.max_xz
    if x0 > high.x or x0 + 15 < low.x or z0 > high.y or z0 + 15 < low.y:
        return {}
    return _validate(generator, region, bounds)


static func _candidate(generator, region: Vector2i) -> Dictionary:
    if generator == null or generator.cave_layout != 2 or generator.silent_lakes_layout != 1:
        return {}
    var seed_value: int = generator.seed_value
    var style := Network._mix(region.x, region.y, seed_value ^ STYLE_SALT)
    if (style & 7) != 0:
        return {}
    var hall := Network.center(region.x, region.y, seed_value)
    var u := Vector2i.RIGHT
    for _turn in (style >> 5) & 3:
        u = Vector2i(-u.y, u.x)
    var v := Vector2i(-u.y, u.x)
    var xz := Vector2i(hall.x, hall.z) + OFFSET.x * u + OFFSET.y * v
    var extent := HALF.x * u.abs() + HALF.y * v.abs()
    return {"center": hall, "style_seed": style, "radius": RADIUS, "_u": u, "_v": v,
        "_xz": xz, "min_xz": xz - extent, "max_xz": xz + extent}


static func _validate(generator, region: Vector2i, p: Dictionary) -> Dictionary:
    var seed_value: int = generator.seed_value
    if Mine.has_mine(region.x, region.y, seed_value):
        return {}
    var center: Vector3i = p.center
    var u: Vector2i = p._u
    var v: Vector2i = p._v
    var h := Network._mix(region.x, region.y, seed_value ^ HALL_SALT)
    var rare := (h & 7) == 0
    var width := (27 if rare else 13) + ((h >> 4) % 10)
    var depth := (21 if rare else 10) + ((h >> 9) % 11)
    var height := (10 if rare else 6) + ((h >> 14) % 4)
    # O canto mais longe define o menor vão do salão principal no retângulo.
    var far := u * (OFFSET.x + HALF.x) + v * (OFFSET.y + HALF.y)
    var dx := float(far.x) / width
    var dz := float(far.y) / depth
    var room := 1.0 - dx * dx - dz * dz
    if room <= 0.0:
        return {}
    var span := floori(height * sqrt(room))
    if span < 3 or height - span > 3:
        return {}
    var feet_y := maxi(7, center.y - span)
    if feet_y + 2 > center.y + span:
        return {}
    var roof_y: int = maxi(generator.SEA_LEVEL + 2, feet_y + 2 + Network.ROOF)
    if generator.height_at(center.x, center.z) < roof_y:
        return {}
    if not Roots.plan(generator, region).is_empty() or not Rust.plan(generator, region, true).is_empty():
        return {}
    if not Crystal.plan(generator, region, true).is_empty():
        return {}
    var low: Vector2i = p.min_xz
    var high: Vector2i = p.max_xz
    for z in range(low.y, high.y + 1):
        for x in range(low.x, high.x + 1):
            if generator.height_at(x, z) < roof_y:
                return {}

    var xz: Vector2i = p._xz
    var bank := xz - u * HALF.x - v
    p["water_y"] = feet_y - 1
    p["lake_center"] = Vector3i(xz.x, feet_y, xz.y)
    p["dry_entry"] = Vector3i(bank.x, feet_y, bank.y)
    p["_roof"] = roof_y
    p["_cover_y"] = center.y + height + 1
    var candidates: Array[Dictionary] = []
    for local: Vector2i in BANKS:
        var dry := xz + u * local.x + v * local.y
        var wet := dry - v * signi(local.y)
        if (dry.x >> 4) == (wet.x >> 4) and (dry.y >> 4) == (wet.y >> 4):
            candidates.append({"cell": Vector3i(dry.x, feet_y, dry.y), "water": Vector3i(wet.x, feet_y - 1, wet.y)})
    p["candidates"] = candidates
    return p


static func _is_basin(local: Vector2i) -> bool:
    return absi(local.x) <= 3 and absi(local.y) <= 2 and not (absi(local.x) == 3 and absi(local.y) == 2)


static func stamp(blocks: PackedByteArray, hmap: PackedInt32Array, x0: int, z0: int, p: Dictionary) -> void:
    if p.is_empty():
        return
    var low: Vector2i = p.min_xz
    var high: Vector2i = p.max_xz
    var lake: Vector2i = p._xz
    var u: Vector2i = p._u
    var v: Vector2i = p._v
    var surface: int = p.water_y
    var bottom := surface - 2
    if bottom < 4 or surface >= 126:
        return
    for z in range(maxi(z0, low.y), mini(z0 + 15, high.y) + 1):
        for x in range(maxi(x0, low.x), mini(x0 + 15, high.x) + 1):
            var column := (x - x0) + ((z - z0) << 4)
            if hmap[column] < int(p._roof):
                continue
            var rel := Vector2i(x, z) - lake
            var basin := _is_basin(Vector2i(rel.x * u.x + rel.y * u.y, rel.x * v.x + rel.y * v.y))
            for y in range(bottom, surface + 1):
                var i := column + (y << 8)
                var before := int(blocks[i])
                if before == Ids.BEDROCK:
                    continue
                if basin and y > bottom:
                    blocks[i] = Ids.WATER
                elif before not in Anchor.NATURAL_FLOORS or before in [Ids.SAND, Ids.GRAVEL]:
                    blocks[i] = Ids.STONE
            if basin:
                _ensure_cover(blocks, column, hmap[column], p._cover_y)


static func _ensure_cover(blocks: PackedByteArray, column: int, ground_y: int, cover_y: int) -> void:
    # Ruído 3D pode abrir um poço até o topo. Use o mesmo critério do jogo
    # para sombra; em terreno normal o primeiro bloco duro já encerra a leitura.
    for y in range(ground_y, cover_y - 1, -1):
        if Blocks.HARD_BLOCK[blocks[column + (y << 8)]] == 1:
            return
    # Fica acima da elipse principal, sem reduzir a altura dentro do lago.
    blocks[column + (cover_y << 8)] = Ids.STONE
