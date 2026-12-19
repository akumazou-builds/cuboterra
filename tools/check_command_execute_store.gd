extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Board = preload("res://scripts/systems/command_scoreboard.gd")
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
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA execute store", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    _submit(game, "/scoreboard objectives add src dummy Source")
    _submit(game, "/scoreboard objectives add out dummy Results")
    _submit(game, "/scoreboard objectives setdisplay sidebar out")
    _submit(game, "/scoreboard players set zero src 0")
    _submit(game, "/scoreboard players set low src -2147483648")
    _submit(game, STORE + "result score negative out run scoreboard players get low src")
    _check(_score(game, "out", "negative") == -2147483648 and "-2147483648" in game.hud.get_node("CommandScoreboard").get_child(0).text,
        "resultado copia inteiro negativo mínimo e atualiza o placar")
    _submit(game, STORE + "success score @s out run scoreboard players get zero src")
    _check(_score(game, "out", "@s") == 1, "zero registrado é uma consulta bem-sucedida")
    _submit(game, STORE + "success score @s out run scoreboard players get absent src")
    _check(_score(game, "out", "@s") == 0 and _score(game, "src", "absent") == null, "consulta sem pontuação guarda sucesso zero sem criar origem")
    _submit(game, STORE + "result score negative out run scoreboard players get absent src")
    _check(_score(game, "out", "negative") == 0, "consulta sem pontuação guarda resultado zero")
    _submit(game, "/time set noon")
    _submit(game, STORE + "result score clock out run time query daytime")
    _check(_score(game, "out", "clock") == 6000, "consulta nativa do horário guarda ticks")
    settings.set_language("es")
    _submit(game, "/xp set @s 4 levels")
    _submit(game, "/xp set @s 3 points")
    _submit(game, STORE + "result score level out run minecraft:xp query @s levels")
    _submit(game, STORE + "result score points out run experience query @p points")
    _check(_score(game, "out", "level") == 4 and _score(game, "out", "points") == 3,
        "experiência usa valores reais mesmo após trocar o idioma")
    var apples: int = game.inventory.count_of(Ids.APPLE)
    _submit(game, STORE + "success score points out run give @s apple 2")
    _submit(game, STORE + "result score points out run xp query @e points")
    _submit(game, STORE + "result score @e out run time query daytime")
    _submit(game, STORE + "result score points missing run experience query @s points")
    _check(_score(game, "out", "points") == 3 and _score(game, "out", "@e") == null
        and not game.meta[Board.SAVE_KEY].objectives.has("missing") and game.inventory.count_of(Ids.APPLE) == apples,
        "consulta ou destino inválido não altera o placar nem executa comando mutável")
    _submit(game, "/execute if score zero src matches 0 run execute store result score nested out run xp query @s levels")
    _submit(game, "/execute if score zero src matches 1 run execute store result score nested out run xp query @s points")
    _check(_score(game, "out", "nested") == 4, "condição antiga encadeia store sem liberar condição falsa")
    _submit(game, "/scoreboard objectives add cap dummy")
    for i in range(Board.MAX_HOLDERS):
        game.chat._command("scoreboard players set h%d cap 1" % i)
    _submit(game, STORE + "result score overflow cap run xp query @s points")
    _submit(game, STORE + "result score h0 cap run xp query @s points")
    _check(_score(game, "cap", "overflow") == null and _score(game, "cap", "h0") == 3
        and game.meta[Board.SAVE_KEY].objectives.cap.scores.size() == Board.MAX_HOLDERS, "limite respeitado; titular existente pode ser atualizado")
    _check(game.save_game(), "grava placar do mundo")
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _check(_score(game, "out", "nested") == 4 and _score(game, "out", "@s") == 0
        and _score(game, "out", "clock") == 6000, "pontuações novas e zero reaparecem no save")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    quit(int(failures > 0))
