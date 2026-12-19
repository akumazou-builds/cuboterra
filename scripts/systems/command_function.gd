extends RefCounted
## Explicit, edition-specific built-ins. No user-authored source or filesystem paths.
const USAGE := "/function <cuboterra:camp_dawn|cuboterra:survey|cuboterra:gear_check|cuboterra:surface_delta|cuboterra:clock_ticks|cuboterra:camp_clock>"
const Return = preload("res://scripts/systems/command_function_return.gd")
const MAX_DEPTH := 4
const MAX_STEPS := 64
const SURFACE_ID := "cuboterra:surface_delta"
const DataPack = preload("res://scripts/systems/command_datapack.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const ROUTINES := DataPack.FUNCTIONS
const CACHE_META := &"_command_builtin_programs"
const RELOAD_USAGE := "/reload"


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


static func reload_bundle(game: Node, args: PackedStringArray) -> String:
    if not can_run(game):
        return _tr("Comando indisponível. Use /help.")
    if args.size() != 1:
        return _tr("Uso: %s") % RELOAD_USAGE
    # Compile a complete replacement first, without touching world progress,
    # pack enablement or the scheduled routine queue. The source is bundled.
    var programs := _compile_programs()
    game.set_meta(CACHE_META, programs)
    return _tr("Rotinas internas recarregadas: %d.") % programs.size()


static func _compile_programs() -> Dictionary:
    var programs := {}
    for id: String in ROUTINES:
        programs[id] = _compile_steps(ROUTINES[id])
    return programs


static func _compile_steps(steps: Array) -> Array[Dictionary]:
    var program: Array[Dictionary] = []
    for step: String in steps:
        program.append({"text": step, "tokens": step.split(" ", false)})
    return program


static func _programs(game: Node) -> Dictionary:
    # Node metadata is ephemeral; game.meta is the persisted world dictionary.
    if not game.has_meta(CACHE_META):
        game.set_meta(CACHE_META, _compile_programs())
    return game.get_meta(CACHE_META)


static func apply(game: Node, args: PackedStringArray, dispatch: Callable, query: Callable = Callable()) -> String:
    if args.size() != 2:
        return _tr("Uso: %s") % USAGE
    return run(game, args[1], dispatch, query)


static func run(game: Node, id: String, dispatch: Callable, query: Callable = Callable()) -> String:
    return run_outcome(game, id, dispatch, query).text


static func run_outcome(game: Node, id: String, dispatch: Callable, query: Callable = Callable()) -> Outcome:
    if not can_run(game):
        return Outcome.new().finish([_tr("Comando indisponível. Use /help.")])
    return _run_routine(game, id, dispatch, query, {"remaining": MAX_STEPS, "programs": _programs(game)}, 0)


static func _run_routine(game: Node, id: String, dispatch: Callable, query: Callable, budget: Dictionary, depth: int) -> Outcome:
    if not can_run(game):
        return Outcome.new().finish([_tr("Comando indisponível. Use /help.")])
    if not has_function(id):
        return Outcome.new().finish([_tr("Função desconhecida. Veja /help function.")])
    if not DataPack.routines_enabled(game.meta):
        return Outcome.new().finish([_tr(DataPack.DISABLED)])
    return _run_compiled(game, id, budget["programs"][id], dispatch, query, budget, depth)


## Former entry point retained for isolated program-flow fixtures.
static func _run_steps(game: Node, id: String, steps: Array, dispatch: Callable, query: Callable, budget: Dictionary, depth: int) -> Outcome:
    if not budget.has("programs"):
        budget["programs"] = _programs(game)
    return _run_compiled(game, id, _compile_steps(steps), dispatch, query, budget, depth)


static func _run_compiled(game: Node, id: String, steps: Array, dispatch: Callable, query: Callable, budget: Dictionary, depth: int) -> Outcome:
    var outcome := Outcome.new()
    if depth >= MAX_DEPTH:
        return outcome.finish([_tr("Comandos encadeados demais.")])
    var results: PackedStringArray = [_tr("Função executada: %s.") % id]
    var surface_delta: Variant = null
    for instruction: Dictionary in steps:
        var step: String = instruction["text"]
        var tokens: PackedStringArray = instruction["tokens"]
        if budget["remaining"] <= 0:
            results.append(_tr("Comandos encadeados demais."))
            return outcome.finish(results)
        budget["remaining"] -= 1
        if step == "$sample_surface_delta":
            surface_delta = _surface_delta(game)
            continue
        if step == "$if_unavailable return fail":
            if surface_delta != null:
                continue
            tokens = PackedStringArray(["return", "fail"])
        if step == "return $surface_delta":
            tokens = PackedStringArray(["return", str(surface_delta) if surface_delta is int else "fail"])
        if step == "$local_dawn":
            game.sky.set_daytime_ticks(1000)
            results.append(_tr("Hora ajustada para %s.") % game.sky.clock_text())
            continue
        if not tokens.is_empty() and tokens[0] == "return":
            var child := func(child_id: String) -> Dictionary:
                var called := _run_routine(game, child_id, dispatch, query, budget, depth + 1)
                return {"success": called.has_return and called.success, "result": called.value}
            var value := Return.evaluate(tokens, query, child)
            outcome.has_return = true
            outcome.success = value["success"]
            outcome.value = value["result"]
            if id == SURFACE_ID:
                if outcome.success:
                    results.append(_tr("Distância vertical da superfície natural: %+d blocos.") % outcome.value)
                else:
                    results.append(_tr("Não foi possível medir a superfície natural na posição atual."))
            elif outcome.success:
                results.append(_tr("A função retornou %d.") % outcome.value)
            else:
                results.append(_tr("A função terminou sem sucesso."))
            return outcome.finish(results)
        if tokens.size() == 2 and tokens[0] == "function":
            # An ordinary child call cannot return from its parent.
            var nested := _run_routine(game, tokens[1], dispatch, query, budget, depth + 1)
            results.append(nested.text)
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


static func _tr(key: String) -> String:
    return String(TranslationServer.translate(key))
