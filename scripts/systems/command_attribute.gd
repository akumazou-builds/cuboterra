extends RefCounted
## Solo movement attribute, mapped to the existing walking/sprint controller.

const USAGE := "/attribute <@s|@p|@a> movement_speed <get [scale]|base get [scale]|base set <value>>"
const SAVE_KEY := "command_movement_speed_v1"


static func apply(game: Node, args: PackedStringArray) -> String:
    if (not game.started or game._leaving or game._lan_mode or game.hunger_games
            or game.player.spectator or game.stats.dead):
        return _tr("Comando indisponível. Use /help.")
    if args.size() < 4 or args[1] not in ["@s", "@p", "@a"]:
        return _usage()
    if args[2].trim_prefix("minecraft:").trim_prefix("generic.") != "movement_speed":
        return _tr("Atributo não suportado. Use movement_speed.")
    var stats = game.stats
    var base: float = stats.command_movement_speed
    if args[3] == "get" and args.size() <= 5:
        return _read(base * stats.movement_effect_factor(), args[4] if args.size() == 5 else "1")
    if args[3] == "base" and args.size() in [5, 6]:
        if args[4] == "get":
            return _read(base, args[5] if args.size() == 6 else "1")
        if args[4] == "set" and args.size() == 6:
            var value := _number(args[5])
            if not stats.set_command_movement_speed(value):
                return _tr("A velocidade base deve estar entre 0.025 e 0.200.")
            return _tr("Velocidade base definida: %.3f.") % value
    return _usage()


static func _read(value: float, token: String) -> String:
    var scale := _number(token)
    if not is_finite(scale) or absf(scale) > 1000000.0:
        return _usage()
    return _tr("Atributo movement_speed: %.3f.") % [value * scale]


static func _number(raw: String) -> float:
    return float(raw) if raw.length() <= 24 and raw.is_valid_float() else NAN


static func _usage() -> String:
    return _tr("Uso: %s") % USAGE


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
