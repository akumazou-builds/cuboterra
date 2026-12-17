extends RefCounted
## Jardim e pontos cerimoniais em um salão natural. Não escreve terreno,
## não cria geometria física nem registra novos dados no mundo.
const Network = preload("res://scripts/voxel/cave_network.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const Crystal = preload("res://scripts/voxel/crystal_cathedral_plan.gd")
const Lake = preload("res://scripts/voxel/silent_lake_plan.gd")
const Furnace = preload("res://scripts/voxel/earth_furnace_plan.gd")

const STYLE_SALT := 0x4a415244
const HALL_SALT := 6821
const RADIUS := 14
# A decoração ocupa o anel exterior. Não toma os eixos das galerias ou
# a parte livre ao redor do nascedouro do possível encontro futuro.
const RIM := [Vector2i(-7, -5), Vector2i(-4, -8), Vector2i(5, -7), Vector2i(8, -4),
    Vector2i(7, 5), Vector2i(4, 8), Vector2i(-5, 7), Vector2i(-8, 4)]
# Uma entrada prática antes do centro. O resolvedor de cerimônia só monta
# o altar com apoio firme, aproximação real e chunks ativos.
const RITUAL := [Vector2i(-7, 1), Vector2i(-7, -1), Vector2i(-6, 2), Vector2i(-6, -2),
    Vector2i(7, 1), Vector2i(7, -1), Vector2i(-1, -7), Vector2i(1, 7)]


## Só pule outras variantes quando todas acabaram de rejeitar esta região.
## A Mina é sempre excluída. center é o centro geométrico alto do salão;
## ritual_sites são células aos pés e mantêm a ordem de preferência.
static func plan(generator, region: Vector2i, previous_themes_absent: bool = false) -> Dictionary:
    if generator == null or generator.cave_layout not in [1, 2]:
        return {}
    var seed_value: int = generator.seed_value
    var style_seed := Network._mix(region.x, region.y, seed_value ^ STYLE_SALT)
    if (style_seed & 3) == 3 or Mine.has_mine(region.x, region.y, seed_value):
        return {}
    var shape := Network._mix(region.x, region.y, seed_value ^ HALL_SALT)
    var rare := (shape & 7) == 0
    var width := (27 if rare else 13) + ((shape >> 4) % 10)
    var depth := (21 if rare else 10) + ((shape >> 9) % 11)
    var height := (10 if rare else 6) + ((shape >> 14) % 4)
    if width < 16 or depth < 14 or height < 7:
        return {}
    var center := Network.center(region.x, region.y, seed_value)
    var roof: int = maxi(generator.SEA_LEVEL + 2, center.y + Network.ROOF + height)
    if generator.height_at(center.x, center.z) < roof:
        return {}
    if not previous_themes_absent:
        if not Roots.plan(generator, region).is_empty() or not Rust.plan(generator, region, true).is_empty():
            return {}
        if not Crystal.plan(generator, region, true).is_empty() or not Lake.plan(generator, region).is_empty():
            return {}
        if not Furnace.plan(generator, region, true).is_empty():
            return {}

    var ellipse := Vector3i(width, height, depth)
    var candidates: Array[Dictionary] = []
    var ritual_sites: Array[Vector3i] = []
    # Rotação de meia volta muda a ordem visual, sem trocar a entrada bem sinalizada.
    var flip := -1 if (style_seed & 16) != 0 else 1
    for offset: Vector2i in RIM:
        var site := _column(generator, center, offset * flip, ellipse, roof)
        if site.y >= 0:
            candidates.append({"cell": site, "support": site + Vector3i.DOWN})
    for offset: Vector2i in RITUAL:
        var site := _column(generator, center, offset, ellipse, roof)
        if site.y >= 0:
            ritual_sites.append(site)
    if candidates.size() < 4 or ritual_sites.size() < 3:
        return {}
    return {"center": center, "radius": RADIUS, "style_seed": style_seed,
        "candidates": candidates, "ritual_sites": ritual_sites}


static func _column(generator, center: Vector3i, offset: Vector2i, ellipse: Vector3i, roof: int) -> Vector3i:
    var x := float(offset.x) / ellipse.x
    var z := float(offset.y) / ellipse.z
    var slice := 1.0 - x * x - z * z
    if slice <= 0.0:
        return Vector3i(0, -1, 0)
    var span := floori(ellipse.y * sqrt(slice))
    var feet := maxi(4, center.y - span)
    var cell := Vector3i(center.x + offset.x, feet, center.z + offset.y)
    if feet < 6 or feet + 2 > center.y + span or generator.height_at(cell.x, cell.z) < roof:
        return Vector3i(0, -1, 0)
    return cell
