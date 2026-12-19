extends SceneTree

const Stopwatch = preload("res://scripts/systems/command_stopwatch.gd")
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


func _elapsed(game: Node) -> float:
    return float(_command(game, "/stopwatch query run").split(" ")[2])


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var manager := root.get_node("Game")
    root.get_node("Settings").set_language("en")
    var id: String = root.get_node("SaveManager").create_world("QA stopwatch", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game := await _load(manager, id)
    if game == null:
        quit(2)
        return
    _check(not game.meta.has(Stopwatch.SAVE_KEY), "old and fresh worlds do not need timer metadata")
    _check(_command(game, "/stopwatch create run") == "Stopwatch minecraft:run started.", "creates stopwatch through chat")
    _check(_command(game, "/stopwatch create minecraft:run").contains("already exists"), "same resource in explicit namespace is not duplicated")
    await create_timer(.4).timeout
    var elapsed := _elapsed(game)
    _check(elapsed > .3, "elapsed time follows live world frames")
    paused = true
    var paused_start: float = game.play_time
    await create_timer(.20).timeout
    _check(game.play_time == paused_start, "world stopwatch clock stays still while paused")
    paused = false
    elapsed = _elapsed(game)
    var scaled := _command(game, "/stopwatch query run 2")
    _check(scaled.ends_with("(scaled).") and absf(float(scaled.split(" ")[2]) - elapsed * 2.0) < .01, "scale multiplies live query")
    _check(_command(game, "/stopwatch query run 1e999").begins_with("Usage:"), "rejects non-finite scale")
    _check(_command(game, "/stopwatch restart run").contains("restarted") and _elapsed(game) < .01, "restart resets elapsed")
    await create_timer(0.35).timeout
    var saved_time := _elapsed(game)
    _check(game.save_game(), "saves timer and world clock together")
    manager.return_to_menu()
    await create_timer(.4).timeout
    game = await _load(manager, id)
    if game == null:
        quit(2)
        return
    _check(absf(_elapsed(game) - saved_time) < .15, "save reopens without counting offline/menu time")
    _check(_command(game, "/stopwatch remove run").contains("removed") and not game.meta.has(Stopwatch.SAVE_KEY), "removal erases optional metadata when empty")
    _check(_command(game, "/stopwatch query run").contains("does not exist"), "removed timer stays absent")
    for i in 16:
        _command(game, "/stopwatch create qa:%d" % i)
    _check(_command(game, "/stopwatch create overflow").contains("at most 16"), "bounds per-world timer count")
    game._lan_mode = true
    _check(not _command(game, "/stopwatch query qa:0").contains("Stopwatch qa:0"), "blocked in LAN")
    game._lan_mode = false
    print("STOPWATCH: %d PASS, %d FAIL" % [passed, failed])
    quit(int(failed > 0))
