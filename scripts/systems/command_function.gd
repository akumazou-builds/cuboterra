extends RefCounted
## Explicit, edition-specific built-ins. No user-authored source or filesystem paths.
const USAGE := "/function <cuboterra:camp_dawn|cuboterra:survey|cuboterra:gear_check|cuboterra:surface_delta>"
const DataPack = preload("res://scripts/systems/command_datapack.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const ROUTINES := DataPack.FUNCTIONS


class Outcome extends RefCounted:
    var text := ""
    var has_return := false
    var success := false
    var value := 0

    func finish(lines: PackedStringArray) -> Outcome:
        text = "\n".join(lines)
        return self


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
    return run_outcome(game, id, dispatch).text


static func run_outcome(game: Node, id: String, dispatch: Callable) -> Outcome:
    var outcome := Outcome.new()
    if not can_run(game):
        return outcome.finish([_tr("Comando indisponível. Use /help.")])
    if not has_function(id):
        return outcome.finish([_tr("Função desconhecida. Veja /help function.")])
    if not DataPack.routines_enabled(game.meta):
        return outcome.finish([_tr(DataPack.DISABLED)])
    var results: PackedStringArray = [_tr("Função executada: %s.") % id]
    var surface_delta: Variant = null
    for step: String in ROUTINES[id]:
        if step == "$sample_surface_delta":
            surface_delta = _surface_delta(game)
            continue
        if step == "$if_unavailable return fail":
            if surface_delta == null:
                return _native_return(outcome, results, null)
            continue
        if step == "return $surface_delta":
            return _native_return(outcome, results, surface_delta)
        if step == "$local_dawn":
            game.sky.set_daytime_ticks(1000)
            results.append(_tr("Hora ajustada para %s.") % game.sky.clock_text())
            continue
        if step == "title @s actionbar $camp_ready":
            step = "title @s actionbar " + JSON.stringify({"text": _tr("Acampamento pronto")})
        var reply := String(dispatch.call(step))
        if not reply.is_empty():
            results.append(reply)
    return outcome.finish(results)


static func _surface_delta(game: Node) -> Variant:
    var pos: Vector3 = game.player.global_position
    if not pos.is_finite() or absf(pos.x) > 30000000.0 or absf(pos.z) > 30000000.0 or pos.y < 0.0 or pos.y >= Chunk.HEIGHT:
        return null
    var x := floori(pos.x)
    var z := floori(pos.z)
    if not game.world.is_simulation_active(x, z):
        return null
    var ground: int = game.world.generator.height_at(x, z)
    return floori(pos.y) - (ground + 1)


# These opcodes are trusted pack steps only. Their status never comes from chat text.
static func _native_return(outcome: Outcome, results: PackedStringArray, value: Variant) -> Outcome:
    outcome.has_return = true
    outcome.success = value is int
    outcome.value = int(value) if outcome.success else 0
    if outcome.success:
        results.append(_tr("Distância vertical da superfície natural: %+d blocos.") % outcome.value)
    else:
        results.append(_tr("Não foi possível medir a superfície natural na posição atual."))
    return outcome.finish(results)


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
