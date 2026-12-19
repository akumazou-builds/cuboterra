extends SceneTree
const Board = preload("res://scripts/systems/command_scoreboard.gd")

const Ids = preload("res://scripts/core/ids.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _press(action: StringName) -> void:
    var event := InputEventAction.new()
    event.action = action
    event.pressed = true
    root.push_input(event)
    var released := event.duplicate() as InputEventAction
    released.pressed = false
    root.push_input(released)


func _submit(game: Node, text: String) -> String:
    if not game.chat.visible:
        _press("command_chat")
    if not game.chat.visible:
        _check(false, "atalho abre chat")
        return ""
    game.chat.input.text = text
    game.chat.input.text_submitted.emit(game.chat.input.text)
    return game.chat._entries.back()


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA calendar", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    _check(_submit(game, "/time query day") == "World day: 0.", "mundo sem calendario começa no dia zero")
    _submit(game, "/gamerule advance_time false")
    _submit(game, "/time set 49000")
    _check(_submit(game, "/time query day") == "World day: 2." and "1000 ticks" in _submit(game, "/time query daytime"), "set numérico usa calendário absoluto")
    _submit(game, "/time add 49000")
    _check(_submit(game, "/time query day") == "World day: 4." and "2000 ticks" in _submit(game, "/time query daytime"), "add conta ciclos inteiros")
    _submit(game, "/time set 47999")
    _check(_submit(game, "/time query day") == "World day: 1." and "23999 ticks" in _submit(game, "/time query daytime"), "um tick antes do amanhecer")
    _submit(game, "/time add 1")
    _check(_submit(game, "/time query day") == "World day: 2." and "0 ticks" in _submit(game, "/time query daytime"), "cruza amanhecer no tick correto")
    _submit(game, "/time set 65999")
    _submit(game, "/time add 1")
    _check(_submit(game, "/time query day") == "World day: 2." and "18000 ticks" in _submit(game, "/time query daytime"), "meia-noite não começa outro dia Java")
    _submit(game, "/time set 95999")
    _submit(game, "/gamerule advance_time true")
    var until := Time.get_ticks_msec() + 2000
    while game.sky.calendar_day != 4 and Time.get_ticks_msec() < until:
        await process_frame
    _submit(game, "/gamerule advance_time false")
    _check(game.sky.calendar_day == 4 and game.sky.daytime_ticks() < 100, "ciclo natural cruza amanhecer pela cena")
    _submit(game, "/function cuboterra:camp_dawn")
    if game.chat.visible:
        _press("pause")
    _check(game.sky.calendar_day == 4 and game.sky.daytime_ticks() == 1000, "rotina mantém o dia atual")
    var expected := posmod(floori(float(game.play_time) * 20.0), 2147483647)
    _check(_submit(game, "/time query gametime") == "Active world play time: %d ticks." % expected, "gametime usa relógio de jogo, não tempo solar")
    _press("pause")
    var play_time: float = game.play_time
    await create_timer(0.30, true).timeout
    _check(paused and is_equal_approx(play_time, float(game.play_time)) and game.sky.daytime_ticks() == 1000, "pausa não avança qualquer relógio")
    game._resume()
    _submit(game, "/scoreboard objectives add day_counter dummy")
    _submit(game, "/execute store result score @s day_counter run time query day")
    _check(game.meta[Board.SAVE_KEY].objectives.day_counter.scores["@s"] == 4, "dia retorna valor tipado ao placar")
    game.sky.wake_next_morning(3)
    _check(game.sky.calendar_day == 4, "dormir perto do amanhecer não duplica o dia já virado")
    game.sky.wake_next_morning(4)
    _check(game.sky.calendar_day == 5 and game.sky.daytime_ticks() == 1000, "sono usa a manhã do próximo dia")
    _check(game.save_game(), "salvamento normal conserva relógios")
    manager.return_to_menu()
    await scene_changed
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _check(_submit(game, "/time query day") == "World day: 5." and float(game.play_time) + 0.000001 >= play_time, "dia e tempo ativo reabrem juntos")
    _submit(game, "/time set day")
    _check(_submit(game, "/time query day") == "World day: 0." and game.sky.daytime_ticks() == 1000, "preset segue tempo absoluto de Java")
    quit(int(failures > 0))
