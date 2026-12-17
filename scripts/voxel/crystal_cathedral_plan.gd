extends RefCounted
## Seleção rarefeita de salões naturais altos. Só lê colunas de terreno;
## a decoração verifica o teto e a folga em voxels prontos, sem modificá-los.
const Network = preload("res://scripts/voxel/cave_network.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Rust = preload("res://scripts/voxel/rust_gallery_plan.gd")
const HALL_SALT := 6821 # Mesma variação natural de CaveNetwork.
const STYLE_SALT := 0x43524953
const RADIUS := 15
# Um anel diagonal deixa livres os eixos de chegada das quatro galerias.
const OFFSETS := [Vector2i(-9, -7), Vector2i(-4, -10), Vector2i(7, -9), Vector2i(10, -4),
    Vector2i(9, 7), Vector2i(4, 10), Vector2i(-7, 9), Vector2i(-10, 4)]


## `previous_themes_absent` só é usado quando os dois outros planos
## acabaram de retornar vazio na mesma região e com o mesmo gerador.
static func plan(generator, region: Vector2i, previous_themes_absent: bool = false) -> Dictionary:
    if generator == null or generator.cave_layout not in [1, 2]:
        return {}
    var seed_value: int = generator.seed_value
    var shape := Network._mix(region.x, region.y, seed_value ^ HALL_SALT)
    if (shape & 7) != 0 or Mine.has_mine(region.x, region.y, seed_value):
        return {}
    var center := Network.center(region.x, region.y, seed_value)
    var width := 27 + ((shape >> 4) % 10)
    var depth := 21 + ((shape >> 9) % 11)
    var height := 10 + ((shape >> 14) % 4)
    var dry_height: int = generator.SEA_LEVEL + 2
    var full_roof := maxi(dry_height, center.y + Network.ROOF + height)
    if generator.height_at(center.x, center.z) < full_roof:
        return {}
    if not previous_themes_absent and (not Roots.plan(generator, region).is_empty()
            or not Rust.plan(generator, region, true).is_empty()):
        return {}

    var style_seed := Network._mix(region.x, region.y, seed_value ^ STYLE_SALT)
    var candidates: Array[Vector3i] = []
    var supports := {}
    var rim_roof := maxi(dry_height, center.y + Network.ROOF + height - 2)
    var quarter_turn := (style_seed >> 4) & 3
    for offset: Vector2i in OFFSETS:
        for _turn in quarter_turn:
            offset = Vector2i(-offset.y, offset.x)
        var candidate := center + Vector3i(offset.x, 2, offset.y)
        var surface_y: int = generator.height_at(candidate.x, candidate.z)
        if surface_y < rim_roof:
            continue
        # Envelope do único salão raro principal. Se a sonda achar pedra
        # acima da previsão, a coluna não decorará um teto alterado.
        var dz := float(offset.y) / depth
        var dx := float(offset.x) / width
        var span := floori(height * sqrt(maxf(0.0, 1.0 - dz * dz - dx * dx)))
        var support_y := mini(surface_y - Network.ROOF, center.y + span) + 1
        if support_y <= candidate.y:
            continue
        candidates.append(candidate)
        supports[candidate] = support_y
    if candidates.size() < 3:
        return {}
    return {"center": center, "radius": RADIUS, "style_seed": style_seed, "candidates": candidates,
        "supports": supports}
