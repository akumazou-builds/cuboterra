extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Board = preload("res://scripts/systems/command_scoreboard.gd")
const Function = preload("res://scripts/systems/command_function.gd")
const Return = preload("res://scripts/systems/command_function_return.gd")
const ROUTINE := "cuboterra:surface_delta"
const STORE := "/execute store "
var failures := 0

func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _press(action: StringName) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = true
    root.push_input(event)
    var released := event.duplicate() as InputEventAction
    released.pressed = false
    root.push_input(released)


func _submit(game: Node, text: String) -> void:
    _press("command_chat")
    if not game.chat.visible:
        _check(false, "atalho abre chat")
        return
    game.chat.input.text = text
    game.chat.input.text_submitted.emit(game.chat.input.text)
    print("CHAT ", game.chat._entries.back())


func _score(game: Node, id: String, holder: String) -> Variant:
    return game.meta[Board.SAVE_KEY].objectives[id].scores.get(holder)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var settings := root.get_node("Settings")
    settings.set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA function return", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var player: Node3D = game.player
    var p := Vector3i(player.position.floor()) + Vector3i.RIGHT * 2
    var ground: int = game.world.generator.height_at(p.x, p.z)
    var feet := Vector3(float(p.x) + 0.5, ground + 1.05, float(p.z) + 0.5)
    _submit(game, "/scoreboard objectives add survey dummy")
    player.teleport(feet - Vector3.UP * 5)
    _submit(game, "/function " + ROUTINE)
    _check("-5" in game.chat._entries.back(), "rotina direta informa diferença de cinco blocos abaixo do terreno")
    _submit(game, STORE + "result score signed survey run function " + ROUTINE)
    _check(_score(game, "survey", "signed") == -5, "store grava retorno assinado de rotina real")
    player.teleport(feet)
    _submit(game, STORE + "result score zero survey run function " + ROUTINE)
    _submit(game, STORE + "success score worked survey run function " + ROUTINE)
    _check(_score(game, "survey", "zero") == 0 and _score(game, "survey", "worked") == 1,
        "retorno zero é um resultado válido e conta sucesso")
    player.teleport(feet + Vector3.UP * 150)
    _submit(game, "/function " + ROUTINE)
    var failure_line := String(TranslationServer.translate("Não foi possível medir a superfície natural na posição atual."))
    var distance_format := String(TranslationServer.translate("Distância vertical da superfície natural: %+d blocos."))
    _check(failure_line in game.chat._entries.back() and not (distance_format % 0) in game.chat._entries.back(),
        "return fail termina a rotina antes da resposta de sucesso")
    _submit(game, STORE + "success score worked survey run function " + ROUTINE)
    _submit(game, STORE + "result score signed survey run function " + ROUTINE)
    _check(_score(game, "survey", "worked") == 0 and _score(game, "survey", "signed") == 0,
        "falha grava zero no resultado e no indicador de sucesso")

    player.teleport(feet)
    _submit(game, "/scoreboard players set absent survey 6")
    _submit(game, "/weather rain")
    _submit(game, STORE + "result score absent survey_unknown run function cuboterra:camp_dawn")
    _check(game.weather.kind != game.weather.Kind.CLEAR, "destino inválido não dispara rotina com efeitos")
    _submit(game, STORE + "result score absent survey run function cuboterra:camp_dawn")
    _check(game.weather.kind == game.weather.Kind.CLEAR and _score(game, "survey", "absent") == 6,
        "rotina antiga altera clima mas sem retorno não sobrescreve placar")
    _submit(game, STORE + "result score absent survey run function ../../scripts")
    _submit(game, "/return 100")
    _submit(game, "/return fail")
    _check(_score(game, "survey", "absent") == 6 and String(TranslationServer.translate("/return só funciona dentro das rotinas internas.")) in game.chat._entries.back(),
        "ID arbitrário e return fora de rotina não executam nem escrevem")

    var platform := ground + 12
    game.world.set_block(p.x, platform - 1, p.z, Ids.STONE)
    game.world.set_block(p.x, platform, p.z, Ids.AIR)
    game.world.set_block(p.x, platform + 1, p.z, Ids.AIR)
    player.teleport(Vector3(feet.x, float(platform) + 0.001, feet.z))
    _submit(game, "/schedule function " + ROUTINE + " 5t")
    var queued: bool = game._command_schedule.has_pending()
    var until := Time.get_ticks_msec() + 9000
    while game._command_schedule.has_pending() and Time.get_ticks_msec() < until:
        await process_frame
    var displayed := false
    for label: Node in game.hud._msg_box.get_children():
        if (distance_format % 11) in label.get("text"):
            displayed = true
    _check(queued and not game._command_schedule.has_pending() and displayed,
        "rotina agendada chama mesmo runtime e mede altura pelo HUD")
    _check(_score(game, "survey", "absent") == 6, "agendamento sem store não escreve no placar")
    # These use the actual registry/chat and the same typed query used by execute store.
    _submit(game, "/time set 6000")
    _submit(game, STORE + "result score clock survey run function cuboterra:clock_ticks")
    _submit(game, STORE + "success score clock_ok survey run function cuboterra:clock_ticks")
    _check(_score(game, "survey", "clock") == 6000 and _score(game, "survey", "clock_ok") == 1,
        "return run forwards actual native clock query to the real scoreboard")
    _submit(game, "/weather rain")
    _submit(game, STORE + "result score camp survey run function cuboterra:camp_clock")
    _check(game.weather.kind == game.weather.Kind.CLEAR and _score(game, "survey", "camp") == 1000,
        "ordinary child call continues, return run forwards an approved child outcome")
    _submit(game, "/execute if function cuboterra:clock_ticks run scoreboard players set condition survey 9")
    _check(_score(game, "survey", "condition") == 9, "execute if function reads the same typed return")
    _submit(game, "/time set 0")
    _submit(game, "/execute unless function cuboterra:clock_ticks run scoreboard players set condition survey 4")
    _check(_score(game, "survey", "condition") == 4, "execute unless function treats a successful zero as nonmatching")
    _submit(game, "/execute if entity @s run return run weather rain")
    _check(game.weather.kind == game.weather.Kind.CLEAR and String(TranslationServer.translate(Return.OUTSIDE)) in game.chat._entries.back(),
        "execute never enables return outside the trusted frame or runs its arguments")
    _submit(game, "/help return")
    _check("/return <integer|fail|run <query-or-function>>" in game.chat._entries.back(), "return control forms are documented in chat")
    game.chat.close()
    var run := Callable(game.chat, "_command")
    var query := Callable(game.chat, "_execute_query")
    var flow := Function._run_steps(game, "qa", ["weather rain", "return -2147483648", "weather clear"], run, query, {"remaining": 64}, 0)
    _check(flow.has_return and flow.success and flow.value == -2147483648 and game.weather.kind == game.weather.Kind.RAIN,
        "signed lower bound terminates before later side effects in a trusted frame")
    flow = Function._run_steps(game, "qa", ["return fail", "weather clear"], run, query, {"remaining": 64}, 0)
    _check(flow.has_return and not flow.success and flow.value == 0 and game.weather.kind == game.weather.Kind.RAIN,
        "explicit fail also stops before trailing steps")
    flow = Function._run_steps(game, "qa", ["return run scoreboard players get absent survey"], run, query, {"remaining": 64}, 0)
    _check(flow.has_return and flow.success and flow.value == 6, "reads real score through typed return run")
    flow = Function._run_steps(game, "qa", ["return run scoreboard players get missing survey", "weather clear"], run, query, {"remaining": 64}, 0)
    _check(flow.has_return and not flow.success and flow.value == 0 and game.weather.kind == game.weather.Kind.RAIN,
        "recognized query failure returns failure zero without side effects")
    flow = Function._run_steps(game, "qa", ["return run weather clear"], run, query, {"remaining": 64}, 0)
    _check(flow.has_return and not flow.success and game.weather.kind == game.weather.Kind.RAIN,
        "return run cannot interpret arbitrary mutating commands as queries")
    flow = Function._run_steps(game, "qa", ["return run function cuboterra:camp_dawn"], run, query, {"remaining": 64}, Function.MAX_DEPTH)
    _check(not flow.has_return and game.weather.kind == game.weather.Kind.RAIN, "function depth guard triggers before any side effect")
    var shared_budget := {"remaining": 2}
    flow = Function._run_steps(game, "qa", ["function cuboterra:clock_ticks", "weather clear"], run, query, shared_budget, 0)
    _check(not flow.has_return and shared_budget["remaining"] == 0 and game.weather.kind == game.weather.Kind.RAIN,
        "nested authored frames share one step budget and stop before extra effects")
    flow = Function._run_steps(game, "qa", ["return 2147483648"], run, query, {"remaining": 64}, 0)
    _check(flow.has_return and not flow.success, "literal outside signed 32-bit range is rejected")
    _submit(game, "/datapack disable cuboterra:routines")
    _submit(game, STORE + "result score camp survey run function cuboterra:camp_clock")
    _check(_score(game, "survey", "camp") == 1000 and game.weather.kind == game.weather.Kind.RAIN, "disabled pack blocks nested routine side effects and writes")
    _submit(game, "/datapack enable cuboterra:routines")
    _submit(game, "/xp set @s 3 points")
    flow = Function._run_steps(game, "qa", ["return run xp query @s points"], run, query, {"remaining": 64}, 0)
    _check(flow.has_return and flow.success and flow.value == 3, "return run forwards native XP values")
    flow = Function._run_steps(game, "qa", ["function cuboterra:clock_ticks", "return 5"], run, query, {"remaining": 64}, 0)
    _check(flow.has_return and flow.success and flow.value == 5, "return in an ordinary child call stays within that child")
    flow = Function._run_steps(game, "qa", ["return run function cuboterra:camp_dawn", "weather rain"], run, query, {"remaining": 64}, 0)
    _check(flow.has_return and not flow.success and flow.value == 0 and game.weather.kind == game.weather.Kind.CLEAR,
        "void child runs once, forwards failure zero, and does not resume the parent")
    _submit(game, "/gamerule advance_time false")
    _submit(game, "/time set 6000")
    _submit(game, "/schedule function cuboterra:clock_ticks 5t")
    var clock_queued: bool = game._command_schedule.has_pending()
    until = Time.get_ticks_msec() + 9000
    while game._command_schedule.has_pending() and Time.get_ticks_msec() < until:
        await process_frame
    var clock_displayed := false
    var return_format := String(TranslationServer.translate("A função retornou %d."))
    for label: Node in game.hud._msg_box.get_children():
        if (return_format % 6000) in label.get("text"):
            clock_displayed = true
    _check(clock_queued and not game._command_schedule.has_pending() and clock_displayed,
        "scheduled function also receives and reports the typed native query outcome")
    root.get_node("Sfx").stop_playback()
    manager.return_to_menu()
    await scene_changed
    await create_timer(0.25).timeout
    quit(int(failures > 0))
