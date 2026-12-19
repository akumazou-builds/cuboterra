extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Title = preload("res://scripts/systems/command_title.gd")
const ROOT_COMMAND := "/schedule function cuboterra:camp_dawn "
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


func _idle(seconds: float) -> void:
    await create_timer(seconds, true).timeout


func _queue(game: Node) -> Array:
    return game._command_schedule._queue


func _wait_queue(game: Node, count: int) -> bool:
    var until := Time.get_ticks_msec() + 12000
    while Time.get_ticks_msec() < until and _queue(game).size() != count:
        await process_frame
    return _queue(game).size() == count


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA schedule", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    _submit(game, "/time set midnight")
    _submit(game, "/weather rain")
    _check(game.weather.kind != game.weather.Kind.CLEAR, "chuva inicial pelo chat")
    _submit(game, "/schedule function cuboterra:unknown 1s")
    _submit(game, ROOT_COMMAND + "0s")
    _check(_queue(game).is_empty(), "tempo zero e função fora da lista não criam fila")
    _submit(game, ROOT_COMMAND + "1s append")
    if _queue(game).size() != 1:
        _check(false, "comando de chat cria uma ação futura")
        quit(1)
        return
    _check(true, "comando de chat cria uma ação futura")
    var initial_due: float = _queue(game)[0].due
    var before_pause: float = game.play_time
    _press("pause")
    await _idle(1.2)
    _check(paused and is_equal_approx(game.play_time, before_pause) and _queue(game).size() == 1
        and not game.has_node(Title.NODE_NAME), "pausa não consome prazo nem dispara rotina")
    game._resume()
    _check(game.save_game(), "salva mundo com uma rotina pendente")
    manager.return_to_menu()
    await scene_changed
    await _idle(1.2)
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _check(_queue(game).size() == 1 and is_equal_approx(float(_queue(game)[0].due), initial_due)
        and game.play_time < initial_due and not game.has_node(Title.NODE_NAME),
        "tempo no menu/fora da partida não consome fila salva")
    _check(await _wait_queue(game, 0), "rotina é retirada da fila ao chegar ao prazo de jogo")
    var overlay: Node = game.get_node_or_null(Title.NODE_NAME)
    _check(is_instance_valid(overlay) and overlay._action.is_visible_in_tree() and overlay._action.text == "Camp ready"
        and game.weather.kind == game.weather.Kind.CLEAR and absf(game.sky.time_of_day - (0.25 + 1000.0 / 24000.0)) < 0.02,
        "rotina aplica amanhecer, tempo limpo e título real")
    _submit(game, "/time set midnight")
    _submit(game, "/weather rain")
    await _idle(1.3)
    _check(_queue(game).is_empty() and game.weather.kind != game.weather.Kind.CLEAR
        and game.sky.time_of_day < 0.04, "rotina disparou uma vez, sem repetir depois do consumo")

    _submit(game, ROOT_COMMAND + "8s append")
    _submit(game, ROOT_COMMAND + "9s append")
    _check(_queue(game).size() == 2, "append mantém as duas execuções pendentes")
    _submit(game, ROOT_COMMAND + "12s replace")
    _check(_queue(game).size() == 1 and absf(_queue(game)[0].due - game.play_time - 12.0) < 0.2,
        "replace substitui ambas e usa o novo prazo")
    _submit(game, ROOT_COMMAND + "1s replace")
    _submit(game, "/schedule clear cuboterra:camp_dawn")
    await _idle(1.2)
    _check(_queue(game).is_empty() and game.weather.kind != game.weather.Kind.CLEAR,
        "clear elimina agendamento e prazo passa sem executar a rotina")
    _submit(game, ROOT_COMMAND + "0.5d")
    var day_ok: bool = _queue(game).size() == 1 and absf(_queue(game)[0].due - game.play_time - 600.0) < 0.2
    _submit(game, ROOT_COMMAND + "20t")
    _check(day_ok and _queue(game).size() == 1 and absf(_queue(game)[0].due - game.play_time - 1.0) < 0.2,
        "dias fracionários e ticks explícitos são convertidos; padrão é replace")
    var good_due: float = _queue(game)[0].due
    for token in ["NaN", "-1s", "8d", "1e2s"]:
        _submit(game, ROOT_COMMAND + token)
    _check(_queue(game).size() == 1 and _queue(game)[0].due == good_due, "atrasos inválidos preservam entrada anterior")
    _submit(game, "/schedule clear cuboterra:camp_dawn")
    _submit(game, "/schedule function cuboterra:survey 2s append")
    for entry in 16:
        _submit(game, ROOT_COMMAND + "30s append")
    _check(_queue(game).size() == 16 and _queue(game)[0].id == "cuboterra:survey",
        "fila mantém ordem por prazo e não excede dezesseis entradas")
    _submit(game, ROOT_COMMAND + "40s replace")
    _submit(game, "/schedule clear cuboterra:camp_dawn")
    _check(_queue(game).size() == 1 and _queue(game)[0].id == "cuboterra:survey",
        "replace e clear são restritos ao ID indicado")
    _submit(game, "/schedule clear cuboterra:survey")
    root.get_node("Sfx").stop_playback()
    await _idle(0.2)
    quit(int(failures > 0))
