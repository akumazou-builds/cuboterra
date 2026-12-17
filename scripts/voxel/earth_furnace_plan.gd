extends RefCounted
## Ambientação de flancos profundos de salões naturais. Não edita voxels,
## não tem lume simulado e só calcula quando a região muda.
const Network = preload("res://scripts/voxel/cave_network.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Lake = preload("res://scripts/voxel/silent_lake_plan.gd")

const STYLE_SALT := 0x464f524e
const HALL_SALT := 6821
const RADIUS := 11
const MAX_CENTER_Y := 19
const MAX_FEET_Y := 14
const MIN_FEET_Y := 6
# O anel nunca entra nos eixos das quatro galerias naturais.
const OFFSETS := [Vector2i(-5, -4), Vector2i(-3, -6), Vector2i(4, -5), Vector2i(6, -3),
    Vector2i(5, 4), Vector2i(3, 6), Vector2i(-4, 5), Vector2i(-6, 3)]


## Só pule os outros temas se eles acabaram de rejeitar a mesma região e
## o mesmo gerador. A Mina é sempre preservada, mesmo nesse caminho.
static func plan(generator, region: Vector2i, previous_themes_absent: bool = false) -> Dictionary:
    if generator == null or generator.cave_layout not in [1, 2]:
        return {}
    var seed_value: int = generator.seed_value
    var style_seed := Network._mix(region.x, region.y, seed_value ^ STYLE_SALT)
    if (style_seed & 3) == 3 or Mine.has_mine(region.x, region.y, seed_value):
        return {}
    var center := Network.center(region.x, region.y, seed_value)
    if center.y > MAX_CENTER_Y:
        return {}
    var shape := Network._mix(region.x, region.y, seed_value ^ HALL_SALT)
    var rare := (shape & 7) == 0
    var width := (27 if rare else 13) + ((shape >> 4) % 10)
    var depth := (21 if rare else 10) + ((shape >> 9) % 11)
    var height := (10 if rare else 6) + ((shape >> 14) % 4)
    var roof: int = maxi(generator.SEA_LEVEL + 2, center.y + Network.ROOF + height)
    if generator.height_at(center.x, center.z) < roof:
        return {}
    if not previous_themes_absent:
        if not Roots.plan(generator, region).is_empty() or not Rust.plan(generator, region, true).is_empty():
            return {}
        if not Crystal.plan(generator, region, true).is_empty() or not Lake.plan(generator, region).is_empty():
            return {}
    var quarter_turn := (style_seed >> 5) & 3
    var candidates: Array[Dictionary] = []
    for offset: Vector2i in OFFSETS:
        for _turn in quarter_turn:
            offset = Vector2i(-offset.y, offset.x)
        var dx := float(offset.x) / width
        var dz := float(offset.y) / depth
        var slice := 1.0 - dx * dx - dz * dz
        if slice <= 0.0:
            continue
        var span := floori(height * sqrt(slice))
        # Mesmo fundo previsto pelo recorte de CaveNetwork. O bloco exato
        # é verificado só quando o chunk está ativo; ele nunca é trocado por outro.
        var floor_air_y := maxi(4, center.y - span)
        if floor_air_y < MIN_FEET_Y or floor_air_y > MAX_FEET_Y or floor_air_y + 2 > center.y + span:
            continue
        var cell := Vector3i(center.x + offset.x, floor_air_y, center.z + offset.y)
        if generator.height_at(cell.x, cell.z) < roof:
            continue
        candidates.append({"cell": cell, "support": cell + Vector3i.DOWN})
    if candidates.size() < 3:
        return {}
    return {"center": center, "radius": RADIUS, "style_seed": style_seed, "candidates": candidates}
