extends SceneTree
## Real chat and physics, no direct writes to attribute state. The runway is test-only.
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
    return chat._entries.back()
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
    var id: String = root.get_node("SaveManager").create_world("QA movement attribute", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game = await _load(manager, id)
    if game == null:
        quit(2)
        return
    var spawn: Vector3 = game.player.global_position
    var center := Vector3(floorf(spawn.x) + 0.5, FLOOR_Y + 1.001, floorf(spawn.z) + 0.5)
    for x in range(floori(center.x) - 12, floori(center.x) + 13):
        for z in range(floori(center.z) - 3, floori(center.z) + 4):
            game.world.set_block(x, FLOOR_Y, z, Ids.STONE)
    await _place(game, center)
    _check(_command(game, "/attribute @s minecraft:movement_speed base get") == "Attribute movement_speed: 0.100.", "default value through real chat")
    var normal := await _move(game, "move_right", 40)
    await _place(game, center)
    _check(_command(game, "/attribute @s movement_speed base set 0.2") == "Base movement speed set: 0.200.", "sets base speed through chat")
    var fast := await _move(game, "move_right", 40)
    _check(fast.x - center.x > (normal.x - center.x) * 1.7, "real walking displacement increases")
    _check(_command(game, "/attribute @s movement_speed base set 9").contains("between"), "invalid set gives range error")
    _check(_command(game, "/attribute @s movement_speed base get 10") == "Attribute movement_speed: 2.000.", "rejected change preserves value; scaled base query")
    _command(game, "/effect give @s speed 120 0")
    _check(_command(game, "/attribute @s movement_speed get") == "Attribute movement_speed: 0.240.", "effective query combines base with active Speed")
    _check(_command(game, "/attribute @s movement_speed base get") == "Attribute movement_speed: 0.200.", "base query excludes active Speed")
    _command(game, "/effect clear @s")
    _command(game, "/gamemode creative")
    await _place(game, center + Vector3.UP * 5.0, true)
    var flight_fast_base := await _move(game, "move_right", 35)
    _command(game, "/attribute @s movement_speed base set 0.100")
    await _place(game, center + Vector3.UP * 5.0, true)
    var flight_default := await _move(game, "move_right", 35)
    _check(absf(flight_default.x - flight_fast_base.x) < .14, "creative flight is unchanged")
    _command(game, "/gamemode survival")
    _command(game, "/attribute @s movement_speed base set 0.200")
    await _place(game, center)
    _check(game.save_game(), "saves changed base")
    manager.return_to_menu()
    await process_frame
    await process_frame
    game = await _load(manager, id)
    if game == null:
        quit(2)
        return
    _check(_command(game, "/attribute @s movement_speed base get") == "Attribute movement_speed: 0.200.", "reopen retains attribute")
    var reopened := await _move(game, "move_right", 40)
    _check(reopened.x - center.x > (normal.x - center.x) * 1.7, "reopened movement controller uses persisted attribute")
    _command(game, "/attribute @s movement_speed base set 0.100")
    _check(game.save_game() and not game.meta.has("command_movement_speed_v1"), "reset to normal removes optional save field")
    print("ATTRIBUTE: %d PASS, %d FAIL" % [passed, failed])
    quit(int(failed > 0))
