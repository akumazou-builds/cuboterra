extends RefCounted
## Explicit, edition-specific built-ins. No user-authored source or filesystem paths.
const USAGE := "/function <cuboterra:camp_dawn|cuboterra:survey|cuboterra:gear_check>"
const DataPack = preload("res://scripts/systems/command_datapack.gd")
const ROUTINES := DataPack.FUNCTIONS


static func has_function(id: String) -> bool:
    return ROUTINES.has(id)


static func can_run(game: Node) -> bool:
    return (game.started and not game._leaving and not game._lan_mode and not game.hunger_games
        and not game.spectator and not game.stats.dead)


static func apply(game: Node, args: PackedStringArray, dispatch: Callable) -> String:
    if args.size() != 2:
        return _tr("Uso: %s") % USAGE
    return run(game, args[1], dispatch)


static func run(game: Node, id: String, dispatch: Callable) -> String:
    if not can_run(game):
        return _tr("Comando indisponível. Use /help.")
    if not has_function(id):
        return _tr("Função desconhecida. Veja /help function.")
    if not DataPack.routines_enabled(game.meta):
        return _tr(DataPack.DISABLED)
    var results: PackedStringArray = [_tr("Função executada: %s.") % id]
    for step: String in ROUTINES[id]:
        if step == "$local_dawn":
            game.sky.set_daytime_ticks(1000)
            results.append(_tr("Hora ajustada para %s.") % game.sky.clock_text())
            continue
        if step == "title @s actionbar $camp_ready":
            step = "title @s actionbar " + JSON.stringify({"text": _tr("Acampamento pronto")})
        var reply := String(dispatch.call(step))
        if not reply.is_empty():
            results.append(reply)
    return "\n".join(results)


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
