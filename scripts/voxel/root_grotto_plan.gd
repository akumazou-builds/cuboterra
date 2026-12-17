extends RefCounted
## Escolhe um salão natural sem escrever voxels. Uma consulta por região
## do jogador; nunca gera chunks nem consulta dados do streaming.
const CaveNetwork = preload("res://scripts/voxel/cave_network.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Ids = preload("res://scripts/core/ids.gd")
const ROOTED_BIOMES := [Ids.BIOME_FOREST, Ids.BIOME_DENSE_FOREST, Ids.BIOME_CHERRY,
    Ids.BIOME_SWAMP, Ids.BIOME_AUTUMN, Ids.BIOME_MEADOW]
const ROOF_SAMPLES := [Vector2i(-6, 0), Vector2i(6, 0), Vector2i(0, -6), Vector2i(0, 6)]
# Faixa interna fora dos eixos por onde chegam as galerias cardinais.
const ANCHOR_OFFSETS := [Vector2i(-5, -4), Vector2i(-2, -6), Vector2i(4, -5), Vector2i(6, -2),
    Vector2i(5, 4), Vector2i(2, 6), Vector2i(-4, 5), Vector2i(-6, 2)]
const RADIUS := 10
const ROOT_SALT := 0x5241495A


static func plan(generator, region: Vector2i) -> Dictionary:
    if generator == null or generator.cave_layout < 1:
        return {}
    var seed_value: int = generator.seed_value
    if Mine.has_mine(region.x, region.y, seed_value):
        return {}
    var style_seed := CaveNetwork._mix(region.x, region.y, seed_value ^ ROOT_SALT)
    if (style_seed & 3) == 3:
        return {}
    var center := CaveNetwork.center(region.x, region.y, seed_value)
    var surface: Vector2i = generator.column(center.x, center.z)
    var cover_y := maxi(generator.SEA_LEVEL + 1, center.y + CaveNetwork.ROOF + 10)
    if surface.x < cover_y or surface.y not in ROOTED_BIOMES:
        return {}
    for sample: Vector2i in ROOF_SAMPLES:
        if generator.height_at(center.x + sample.x, center.z + sample.y) < cover_y:
            return {}
    var candidates: Array[Vector3i] = []
    var quarter_turn := (style_seed >> 4) & 3
    for offset: Vector2i in ANCHOR_OFFSETS:
        for turn in quarter_turn:
            offset = Vector2i(-offset.y, offset.x)
        candidates.append(center + Vector3i(offset.x, 2, offset.y))
    return {"center": center, "radius": RADIUS, "style_seed": style_seed, "candidates": candidates}
