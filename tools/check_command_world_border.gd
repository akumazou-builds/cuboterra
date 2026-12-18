extends SceneTree
## Real chat and physics, no direct writes to border state. The runway is test-only.
const Ids = preload("res://scripts/core/ids.gd")
const FLOOR_Y := 94
var passed := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    passed += int(ok)
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", label)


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
    # Go through the same LineEdit submission used when the player presses Enter.
    var chat = game.chat
    chat.open(text)
    chat.input.text_submitted.emit(chat.input.text)
    return str(chat._entries.back())


func _move(game: Node, action: String, frames: int = 64) -> Vector3:
    game.set_gameplay(true)
    var press := InputEventAction.new()
    press.action = action
    press.pressed = true
    press.strength = 1.0
    Input.parse_input_event(press)
    Input.flush_buffered_events()
    for i in frames:
        await physics_frame
    var release := InputEventAction.new()
    release.action = action
    release.pressed = false
    Input.parse_input_event(release)
    Input.flush_buffered_events()
    for i in 8:
        await physics_frame
    return game.player.global_position


func _place(game: Node, point: Vector3, fly: bool = false) -> void:
    game.player.teleport(point)
    game.player.rotation.y = 0.0
    game.player.flying = fly
    for i in 6:
        await physics_frame


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var manager := root.get_node("Game")
    var settings := root.get_node("Settings")
    settings.set_language("en")
    settings.auto_jump = false
    var id: String = root.get_node("SaveManager").create_world("QA world border", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game = await _load(manager, id)
    if game == null:
        quit(2)
        return
    var spawn: Vector3 = game.player.global_position
    var center := Vector3(floorf(spawn.x) + 0.5, FLOOR_Y + 1.001, floorf(spawn.z) + 0.5)
    for x in range(floori(center.x) - 7, floori(center.x) + 8):
        for z in range(floori(center.z) - 3, floori(center.z) + 4):
            game.world.set_block(x, FLOOR_Y, z, Ids.STONE)
    await _place(game, center)
    _check(game.command_world_border_get_diameter() == 60000000.0, "default reports 60,000,000 blocks")
    _check(_command(game, "/worldborder get") == "World border diameter: 60000000.00 blocks.",
        "English chat reports the default diameter")
    var zero := _command(game, "/worldborder add 0")
    _check(zero == "World border diameter: 60000000.00 blocks."
        and not game._command_world_border.active, "querying or adding zero leaves the default border inactive")
    var unrestricted := await _move(game, "move_right")
    _check(unrestricted.x > center.x + 2.7, "default walking is unrestricted")
    await _place(game, center)

    _command(game, "/worldborder center %.1f %.1f" % [center.x, center.z])
    var invalid_center := _command(game, "/worldborder center 29999985 0")
    _check(invalid_center.begins_with("The border center requires valid X/Z coordinates")
        and game._command_world_border.center == Vector2(center.x, center.z), "invalid center preserves the prior valid center")
    _command(game, "/worldborder set 0")
    _check(game.command_world_border_get_diameter() == 60000000.0, "diameter below one is rejected through chat")
    _command(game, "/worldborder set 1")
    _check(game.command_world_border_get_diameter() == 1.0, "one-block diameter accepted through chat")
    var narrow := await _move(game, "move_right")
    _check(narrow.x >= center.x + .46 and narrow.x <= center.x + .51, "on-foot movement is clipped to the one-block-diameter edge")
    _command(game, "/worldborder add 3")
    _check(game.command_world_border_get_diameter() == 4.0, "add changes the diameter relative to the current size")
    await _place(game, center)
    var east := await _move(game, "move_right")
    _check(is_equal_approx(east.x, center.x + 2.0) and absf(east.z - center.z) < .02, "enlarged border stops feet at the correct X edge")
    await _place(game, center)
    var north := await _move(game, "move_forward")
    _check(is_equal_approx(north.z, center.z - 2.0) and absf(north.x - center.x) < .02, "square border also clips the Z edge")

    await _place(game, center + Vector3(2.5, 0.0, 0.0))
    var outside: Vector3 = game.player.global_position
    _command(game, "/worldborder set 2")
    _check(game.player.global_position.distance_to(outside) < .02, "shrinking around an outside player never teleports them")
    var away := await _move(game, "move_right")
    _check(absf(away.x - outside.x) < .02, "an outside player cannot walk farther outward")
    var inward := await _move(game, "move_left", 51)
    _check(inward.x < center.x + .98 and inward.x >= center.x - 1.01, "an outside player may return through the edge")

    _command(game, "/worldborder center %.1f %.1f" % [center.x - 3.0, center.z])
    var moved_center: Vector3 = game.player.global_position
    _check(moved_center.distance_to(inward) < .02, "moving center does not relocate player")
    var still_outside := await _move(game, "move_right")
    _check(still_outside.x <= moved_center.x + .02, "new center immediately limits outward movement")
    await _place(game, center)

    _command(game, "/worldborder center %.1f %.1f" % [center.x, center.z])
    _command(game, "/worldborder set 4")
    _command(game, "/gamemode creative")
    await _place(game, center + Vector3.UP * 7.0, true)
    var flight := await _move(game, "move_right", 38)
    _check(is_equal_approx(flight.x, center.x + 2.0) and absf(flight.y - center.y - 7.0) < .03, "creative flight obeys horizontal edge without changing altitude")
    _command(game, "/gamemode survival")
    await _place(game, center)
    _check(game.save_game(), "normal save writes the active border")
    manager.return_to_menu()
    await scene_changed
    game = await _load(manager, id)
    if game == null:
        quit(2)
        return
    _check(game.command_world_border_get_diameter() == 4.0, "reopened world restores the diameter")
    await _place(game, center)
    var restored := await _move(game, "move_right")
    _check(is_equal_approx(restored.x, center.x + 2.0), "reopened world restores the center and movement gate")

    root.get_node("Sfx").stop_playback()
    await create_timer(.2).timeout
    print("WORLDBORDER: ", passed, " PASS, ", failed, " FAIL")
    quit(int(failed > 0))
