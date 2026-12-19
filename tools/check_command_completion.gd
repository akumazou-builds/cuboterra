extends SceneTree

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


func _tab(game: Node, partial: String) -> String:
    if not game.chat.visible:
        _press("command_chat")
    game.chat.input.text = partial
    var event := InputEventKey.new()
    event.keycode = KEY_TAB
    event.pressed = true
    root.push_input(event)
    return game.chat.input.text


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA command completion", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    _check(_tab(game, "/save-a") == "/save-all ", "Tab completa alias de comando Java")
    _check(_tab(game, "/minecraft:worl") == "/minecraft:worldborder ", "Tab preserva namespace")
    _check(_tab(game, "/ba") == "/ba", "solo não sugere banimento LAN")
    _check(_tab(game, "/fo") == "/forceload ", "Tab completa comando de chunks")
    _check(_tab(game, "/f") == "/f" and "/fillbiome" in game.chat._entries.back()
        and "/function" in game.chat._entries.back(), "lista vários candidatos sem digitar por cima")
    _check(_tab(game, "/time set ") == "/time set ", "não altera parâmetros digitados")
    quit(int(failures != 0))
