extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    passed += int(ok)
    failed += int(not ok)


func _load(manager: Node, id: String) -> Node:
    if not manager.start_world(id):
        return null
    var until := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            return current_scene
        await process_frame
    return null


func _command(game: Node, text: String) -> String:
    var chat = game.chat
    chat.open(text)
    chat.input.text_submitted.emit(chat.input.text)
    return chat._entries.back()



func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var manager := root.get_node("Game")
    root.get_node("Settings").set_language("en")
    var id: String = root.get_node("SaveManager").create_world("QA command functions", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game := await _load(manager, id)
    if game == null:
        quit(2)
        return
    _check(_command(game, "/help function").contains("cuboterra:camp_dawn"), "function is registered in real chat")
    _command(game, "/time set midnight")
    _command(game, "/weather rain")
    var pos: Vector3 = game.player.global_position
    var inv: Array = game.inventory.serialize()
    var result := _command(game, "/function cuboterra:camp_dawn")
    _check(result.contains("/title text displayed.") and result.count("\n") == 3 and game.chat._entries.back().contains("Function ran:"), "shows all native responses together")
    _check(absf(game.sky.time_of_day - (0.25 + 1000.0 / 24000.0)) < .002, "real clock sets dawn")
    _check(game.weather.kind == game.weather.Kind.CLEAR, "native weather clears")
    var title: Node = game.get_node_or_null("CommandTitle")
    _check(title != null and title._action.visible and title._action.text == "Camp ready", "real action bar displays localized message")
    _check(pos == game.player.global_position and inv == game.inventory.serialize(), "routine does not alter position or inventory")
    result = _command(game, "/function cuboterra:survey")
    _check(result.contains("121126") and result.contains("Position"), "survey calls native seed and position")
    _command(game, "/xp set @s 4 levels")
    result = _command(game, "/function cuboterra:gear_check")
    _check(result.contains("XpLevel:4") and result.count("\n") == 3, "gear check queries actual data and two XP values")
    var before: float = game.sky.time_of_day
    _check(_command(game, "/function ../../game").contains("Unknown function") and game.sky.time_of_day == before, "rejects unknown IDs without mutating game")
    game._lan_mode = true
    _check(not _command(game, "/function cuboterra:camp_dawn").contains("Function ran"), "routine blocked in LAN")
    game._lan_mode = false
    print("FUNCTION: %d PASS, %d FAIL" % [passed, failed])
    quit(int(failed > 0))
