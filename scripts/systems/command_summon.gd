extends RefCounted
## Subconjunto solo. Nenhum dado arbitrário de entidade é lido ou executado.
const Animal = preload("res://scripts/systems/animal.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Ids = preload("res://scripts/core/ids.gd")
const USAGE := "Uso: /summon <entidade> [<x> <y> <z>]"
const MAX_ACTIVE_ANIMALS := 18
const MAX_PERSISTENT_ANIMALS := 32
const MAX_DISTANCE := 48.0
# Nome exibido, espécie e caixa conservadora para o ator adulto.
const PASSIVE := {
    "sheep": ["Ovelha", Animal.Kind.SHEEP, 0.36, 1.2],
    "cow": ["Vaca", Animal.Kind.COW, 0.43, 1.42],
    "ox": ["Boi", Animal.Kind.OX, 0.58, 1.56],
    "horse": ["Cavalo", Animal.Kind.HORSE, 0.51, 2.39],
    "pony": ["Pônei", Animal.Kind.PONY, 0.31, 1.43],
    "rabbit": ["Coelho", Animal.Kind.RABBIT, 0.14, 0.45],
    "deer": ["Veado", Animal.Kind.DEER, 0.44, 2.04],
    "bee": ["Abelha", Animal.Kind.BEE, 0.15, 0.48],
    "squirrel": ["Esquilo", Animal.Kind.SQUIRREL, 0.14, 0.46],
    "snow_guardian": ["Guardião de neve", Animal.Kind.SNOW_GUARDIAN, 0.36, 1.7],
}
const HOSTILE := {"zombie": "Zumbi", "skeleton": "Esqueleto"}


static func apply(game, args: PackedStringArray) -> String:
    if game._lan_mode or game.solo_spectator or game.hunger_games or not game.started:
        return _tr("Invocação disponível apenas nos mundos solo normais.")
    if args.size() != 2 and args.size() != 5:
        return _tr(USAGE)
    var key := args[1].to_lower()
    if key.begins_with("minecraft:"):
        key = key.trim_prefix("minecraft:")
    elif key.begins_with("cuboterra:"):
        key = key.trim_prefix("cuboterra:")
    var passive: Array = PASSIVE.get(key, [])
    var hostile: bool = HOSTILE.has(key)
    if not hostile and passive.is_empty():
        return _tr("Entidade não suportada por /summon.")
    var player_position: Vector3 = game.player.global_position
    var candidates: Array[Vector3] = []
    if args.size() == 5:
        candidates.append(Vector3(
            _coordinate(args[2], player_position.x),
            _coordinate(args[3], player_position.y),
            _coordinate(args[4], player_position.z)))
    else:
        for d: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.BACK, Vector3.LEFT]:
            candidates.append(player_position + d * 2.0)
    if hostile:
        if game.mobs.mobs.size() >= game.mobs.MAX_MOBS:
            return _tr("Limite de criaturas hostis atingido.")
    elif game.mobs.animals.size() >= MAX_ACTIVE_ANIMALS or game.mobs.saved_guardians().size() >= MAX_PERSISTENT_ANIMALS:
        return _tr("Limite de animais invocados nesta área ou neste mundo.")
    var box := Body.new()
    box.half_w = 0.3 if hostile else float(passive[2])
    box.height = 1.8 if hostile else float(passive[3])
    for point: Vector3 in candidates:
        if not point.is_finite() or absf(point.x) > 1000000.0 or absf(point.z) > 1000000.0:
            continue
        var cell := Vector3i(point.floor())
        var target := Vector3(cell) + Vector3(.5, .01, .5) if hostile else point
        if target.distance_squared_to(player_position) > MAX_DISTANCE * MAX_DISTANCE or not _has_space(game, box, target):
            continue
        if hostile:
            if not game.mobs.spawn_hostile(cell, key == "skeleton"):
                continue
        elif int(passive[1]) == Animal.Kind.SNOW_GUARDIAN:
            if not game.mobs.spawn_snow_guardian(target, false):
                continue
        else:
            var data := {"persistent": true, "homeless": key == "squirrel"}
            if key == "pony":
                data["juvenile"] = true
                data["growth"] = game.play_time + 120.0
            if game.mobs.spawn_animal(int(passive[1]), target, data) == null:
                continue
        var name: String = HOSTILE[key] if hostile else passive[0]
        return _tr("Entidade invocada: %s.") % _tr(name)
    return _tr("Invocação bloqueada: escolha um local livre, próximo e carregado.")


static func _has_space(game, box, p: Vector3) -> bool:
    if p.y < 1.0 or p.y + box.height >= 128.0 or box.overlaps(game.world, p):
        return false
    var lo := Vector3i((p - Vector3(box.half_w - .001, -.001, box.half_w - .001)).floor())
    var hi := Vector3i((p + Vector3(box.half_w - .001, box.height - .001, box.half_w - .001)).floor())
    for x in range(lo.x, hi.x + 1):
        for z in range(lo.z, hi.z + 1):
            if not game.world.is_simulation_active(x, z):
                return false
            for y in range(lo.y, hi.y + 1):
                var id: int = game.world.get_block(x, y, z)
                if id < 0 or Ids.is_water(id) or game.mobs.cell_blocked(Vector3i(x, y, z))                         or game.player.body.intersects_cell(x, y, z):
                    return false
    return true


static func _coordinate(token: String, origin: float) -> float:
    if token == "~":
        return origin
    if token.begins_with("~"):
        var offset := token.substr(1)
        return origin + float(offset) if offset.is_valid_float() else NAN
    return float(token) if token.is_valid_float() else NAN


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
