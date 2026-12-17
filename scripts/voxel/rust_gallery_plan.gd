extends RefCounted
## Paredes potenciais para as Galerias Ferruginosas. Só decide ao entrar
## numa região de caverna; não gera chunks nem inspeciona/altera voxels.
const Network = preload("res://scripts/voxel/cave_network.gd")
const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Roots = preload("res://scripts/voxel/root_grotto_plan.gd")
const Ids = preload("res://scripts/core/ids.gd")
const WALL_SALT := 0x46455252
const HALL_SALT := 6821 # Mesmo salão principal de CaveNetwork.
const WALL_SEARCH_MARGIN := 4
const MAX_RADIUS := 18
const SIDE_OFFSETS := [5, 6, 7]
const DIRECTIONS := [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]


## A posição candidata é mundial, em ar teórico. O consumidor testa os
## voxels reais e aceita só o apoio seco voltado pela direção cardinal.
static func plan(generator, region: Vector2i, roots_known_absent: bool = false) -> Dictionary:
    if generator == null or generator.cave_layout < 1:
        return {}
    var seed_value: int = generator.seed_value
    if Mine.has_mine(region.x, region.y, seed_value):
        return {}
    var style_seed := Network._mix(region.x, region.y, seed_value ^ WALL_SALT)
    if (style_seed & 7) == 7:
        return {}
    var center := Network.center(region.x, region.y, seed_value)
    var surface: Vector2i = generator.column(center.x, center.z)
    var cover_y := maxi(generator.SEA_LEVEL + 2, center.y + Network.ROOF + 6)
    if surface.x < cover_y or surface.y in [Ids.BIOME_SWAMP, Ids.BIOME_FUNGI]:
        return {}
    if not roots_known_absent and not Roots.plan(generator, region).is_empty():
        return {}

    # Nos salões comuns o anel cabe no entorno imediato. Nos raros, a
    # parede distante não receberia a decoração sem alargar essa janela.
    var shape := Network._mix(region.x, region.y, seed_value ^ HALL_SALT)
    if (shape & 7) == 0:
        return {}
    var width := 13 + ((shape >> 4) % 10)
    var depth := 10 + ((shape >> 9) % 11)
    var height := 6 + ((shape >> 14) % 4)
    var candidates: Array[Dictionary] = []
    var radius := 0
    for i in DIRECTIONS.size():
        var direction: Vector2i = DIRECTIONS[i]
        var across := Vector2i(-direction.y, direction.x)
        var aim_x := direction.x != 0
        var long_side := width if aim_x else depth
        var short_side := depth if aim_x else width
        for sign_side: int in [-1, 1]:
            var salt := (style_seed >> (i * 5 + (0 if sign_side > 0 else 2))) & 7
            # Tente no máximo três desvios transversais. Apoio e faces
            # laterais precisam ficar no mesmo chunk da própria decoração.
            for attempt in SIDE_OFFSETS.size():
                var away: int = SIDE_OFFSETS[(salt + attempt) % SIDE_OFFSETS.size()]
                var rise := 1 + (salt & 1)
                var reach := _last_air(long_side, short_side, height, away, rise)
                if reach < 2:
                    continue
                var offset := direction * reach + across * away * sign_side
                var cell := center + Vector3i(offset.x, rise, offset.y)
                var normal := Vector3i(direction.x, 0, direction.y)
                if not _local_face(cell, normal, center):
                    continue
                if generator.height_at(cell.x, cell.z) < cover_y:
                    continue
                candidates.append({"cell": cell, "direction": normal})
                radius = maxi(radius, mini(MAX_RADIUS, ceili(offset.length()) + WALL_SEARCH_MARGIN))
                break
    if candidates.size() < 2:
        return {}
    return {"center": center, "radius": radius, "style_seed": style_seed, "candidates": candidates}


static func _local_face(cell: Vector3i, direction: Vector3i, center: Vector3i) -> bool:
    var lateral := Vector3i(-direction.z, 0, direction.x)
    var key := Vector2i(cell.x >> 4, cell.z >> 4)
    for point: Vector3i in [cell + direction, cell + lateral, cell - lateral]:
        var gap := Vector2i(point.x - center.x, point.z - center.z)
        if Vector2i(point.x >> 4, point.z >> 4) != key or gap.length_squared() > MAX_RADIUS * MAX_RADIUS:
            return false
    return true


static func _last_air(major: int, minor: int, height: int, sideways: int, rise: int) -> int:
    var lateral := float(sideways) / minor
    var vertical := float(rise) / height
    var distance := floori(major * sqrt(maxf(0.0, 1.0 - lateral * lateral - vertical * vertical)))
    # Na borda aritmética a mesma truncagem do salão decide a última
    # célula livre. Os voxels reais ainda podem divergir pelas galerias.
    if distance > 0:
        var along := float(distance) / major
        if floori(height * sqrt(maxf(0.0, 1.0 - lateral * lateral - along * along))) < rise:
            distance -= 1
    return distance
