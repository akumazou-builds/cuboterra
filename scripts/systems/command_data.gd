extends RefCounted
## A read-only projection of real, public-in-game local player state.
const USAGE := "/data get entity @s [Health|foodLevel|XpLevel|Pos|Rotation [scale]]"
const PATHS := ["Health", "foodLevel", "XpLevel", "Pos", "Rotation"]
const MAX_SCALE := 1000000.0


static func apply(game: Node, args: PackedStringArray) -> String:
    if not game.started or game._leaving or game._lan_mode or game.hunger_games or game.spectator:
        return _tr("Comando indisponível. Use /help.")
    if args.size() < 4 or args.size() > 6 or args[1] != "get" or args[2] != "entity" or args[3] != "@s":
        return _usage()
    var player = game.player
    var p: Vector3 = player.global_position
    var yaw := wrapf(180.0 - rad_to_deg(player.rotation.y), -180.0, 180.0)
    var pitch := -rad_to_deg(player.head.rotation.x)
    var state := {
        "Health": game.stats.health,
        "foodLevel": floori(game.stats.hunger),
        "XpLevel": game.experience.level if game.experience != null else 0,
        "Pos": [p.x, p.y, p.z],
        "Rotation": [yaw, pitch],
    }
    if args.size() == 4:
        var fields := PackedStringArray()
        for key in PATHS:
            fields.append(key + ":" + _format(state[key]))
        return _tr("Dados do jogador: %s.") % ("{" + ", ".join(fields) + "}")
    var key := args[4]
    var index := -1
    if key.ends_with("]") and key.length() >= 4 and key[-3] == "[" and key[-2] in ["0", "1", "2"]:
        index = int(key[-2])
        key = key.left(-3)
    if not state.has(key):
        return _tr("Caminho indisponível. Use Health, foodLevel, XpLevel, Pos ou Rotation.")
    var value: Variant = state[key]
    if index >= 0:
        if not value is Array or index >= value.size():
            return _tr("Caminho indisponível. Use Health, foodLevel, XpLevel, Pos ou Rotation.")
        value = value[index]
    if args.size() == 6:
        if value is Array or not _decimal(args[5]):
            return _usage()
        var scale := float(args[5])
        var result: float = float(value) * scale
        if not is_finite(result) or absf(scale) > MAX_SCALE or absf(result) > 2147483647.0:
            return _usage()
        return _tr("Dados %s (escalados): %d.") % [args[4], floori(result)]
    return _tr("Dados %s: %s.") % [args[4], _format(value)]


static func _decimal(raw: String) -> bool:
    if raw.length() > 24 or not raw.is_valid_float():
        return false
    for c in raw:
        if c not in "0123456789.+-":
            return false
    return true


static func _format(value: Variant) -> String:
    if value is Array:
        var values := PackedStringArray()
        for v in value:
            values.append(_format(v))
        return "[" + ", ".join(values) + "]"
    if value is float:
        return "%.3f" % value
    return str(value)


static func _usage() -> String:
    return _tr("Uso: %s") % USAGE


static func _tr(k: String) -> String:
    return String(TranslationServer.translate(k))
