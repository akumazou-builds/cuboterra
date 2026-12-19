extends RefCounted
## Native read-only biome sampling, with no generation jobs or subscriptions.
const Ids = preload("res://scripts/core/ids.gd")
const GRID_STEP := 64
const GRID_RADIUS := 24
const RANGE := GRID_RADIUS * GRID_STEP
const MAX_COORDINATE := 1000000
const NO_MATCH := Vector2i(2147483647, 2147483647)
const CUBOTERRA := {
    "plains": Ids.BIOME_PLAINS,
    "forest": Ids.BIOME_FOREST,
    "dense_forest": Ids.BIOME_DENSE_FOREST,
    "desert": Ids.BIOME_DESERT,
    "mountains": Ids.BIOME_MOUNTAINS,
    "snowy_region": Ids.BIOME_SNOWY,
    "savanna": Ids.BIOME_SAVANNA,
    "fungal_grove": Ids.BIOME_FUNGI,
    "cherry_grove": Ids.BIOME_CHERRY,
    "flower_meadow": Ids.BIOME_MEADOW,
    "swamp": Ids.BIOME_SWAMP,
    "autumn_forest": Ids.BIOME_AUTUMN,
    "lavender_fields": Ids.BIOME_LAVENDER,
}
const JAVA := {
    "plains": Ids.BIOME_PLAINS,
    "forest": Ids.BIOME_FOREST,
    "desert": Ids.BIOME_DESERT,
    "savanna": Ids.BIOME_SAVANNA,
    "cherry_grove": Ids.BIOME_CHERRY,
    "meadow": Ids.BIOME_MEADOW,
    "swamp": Ids.BIOME_SWAMP,
}
static var _offsets: Array[Vector2i] = []


static func apply(game: Node, raw: String) -> String:
    if not game.started or game._leaving or game._lan_mode or game.hunger_games:
        return _text("Comando indisponível. Use /help.")
    var biome := resolve(raw.to_lower())
    if biome < 0:
        return _text("Bioma desconhecido. Veja /help locate.")
    var position: Vector3 = game.player.global_position
    if not position.is_finite() or absf(position.x) > MAX_COORDINATE or absf(position.z) > MAX_COORDINATE:
        return _text("Posição fora dos limites da busca de biomas.")
    var origin := Vector2i(floori(position.x), floori(position.z))
    var result := find_sample(game.world, origin, biome)
    var label := _text(Ids.BIOME_NAMES[biome])
    if result == NO_MATCH:
        return _text("Não encontrei %s nas amostras em até %d blocos. Tente de outro local.") % [label, RANGE]
    return _text("Amostra de %s · X %d, Z %d · %.1f blocos na horizontal.") % [label, result.x, result.y, sqrt(float((result - origin).length_squared()))]


static func resolve(raw: String) -> int:
    if raw.begins_with("cuboterra:"):
        return int(CUBOTERRA.get(raw.trim_prefix("cuboterra:"), -1))
    if raw.begins_with("minecraft:"):
        return int(JAVA.get(raw.trim_prefix("minecraft:"), -1))
    return int(CUBOTERRA.get(raw, JAVA.get(raw, -1)))


static func find_sample(world, origin: Vector2i, biome: int) -> Vector2i:
    if abs(origin.x) > MAX_COORDINATE or abs(origin.y) > MAX_COORDINATE:
        return NO_MATCH
    if world.get_biome(origin.x, origin.y) == biome:
        return origin
    if _offsets.is_empty():
        _build_offsets()
    for offset in _offsets:
        var point := origin + offset
        if absi(point.x) > MAX_COORDINATE or absi(point.y) > MAX_COORDINATE:
            continue
        if world.get_biome(point.x, point.y) == biome:
            return point
    return NO_MATCH


static func _build_offsets() -> void:
    # Distance buckets are bounded (grid squared radius <= 576). Fixed row
    # order breaks exact ties reproducibly even at negative world coordinates.
    var buckets := {}
    for dz in range(-GRID_RADIUS, GRID_RADIUS + 1):
        for dx in range(-GRID_RADIUS, GRID_RADIUS + 1):
            var distance_sq := dx * dx + dz * dz
            if distance_sq > 0 and distance_sq <= GRID_RADIUS * GRID_RADIUS:
                buckets.get_or_add(distance_sq, []).append(Vector2i(dx * GRID_STEP, dz * GRID_STEP))
    for i in range(1, GRID_RADIUS * GRID_RADIUS + 1):
        if buckets.has(i):
            _offsets.append_array(buckets[i])


static func _text(key: String) -> String:
    return String(TranslationServer.translate(key))
