extends SceneTree

const Title = preload("res://scripts/systems/command_title.gd")
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failed += int(not ok)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var id: String = saves.create_world("Title command QA", 121126, 0, 0, 2)
    if not session.start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < until and not (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started")):
        await process_frame
    if not is_instance_valid(current_scene) or not current_scene.get("started"):
        quit(2)
        return
    var game := current_scene
    _check(game.chat._command("title @r title no") == "The /title target must be @s, @p, or @a in solo mode." and not game.has_node(Title.NODE_NAME), "invalid selector creates no overlay")
    _check(game.chat._command("title @s times 10 -2 20").contains("0 to 12000") and not game.has_node(Title.NODE_NAME), "negative timing rejected before state mutation")
    _check(game.chat._command('title @s subtitle {"text":"A forest awaits"}') == "/title subtitle set.", "literal component accepted")
    var layer = game.get_node(Title.NODE_NAME)
    _check(layer._subtitle_text == "A forest awaits" and not layer._subtitle.is_visible_in_tree(), "subtitle waits for opening title")
    game.chat._command("title @s subtitle {text:'The oak opens'}")
    _check(layer._subtitle_text == "The oak opens", "literal SNBT component accepted")
    _check(game.chat._command("title @s times 0 20 0") == "/title timings updated.", "durations set in ticks")
    game.chat._command("title @s title Welcome  home")
    await process_frame
    _check(layer._title.text == "Welcome  home" and layer._title.is_visible_in_tree() and layer._subtitle.is_visible_in_tree(), "real world draws both lines, preserving literal spaces")
    _check(layer._title.get_global_rect().size.x > 0.0 and layer._title.get_global_rect().size.y > 0.0, "title label is laid out in the viewport")
    game.chat._command('title @p actionbar "Collected 3 logs"')
    _check(layer._action.is_visible_in_tree() and layer._action.text == "Collected 3 logs", "independent action bar is visible")
    _check(game.chat._command('title @s title {"text":"X","extra":["Y"]}') == "The /title text is invalid or empty." and layer._title.text == "Welcome  home", "unsupported rich component does not replace title")
    game.chat._command("title @a clear")
    _check(not layer._title.is_visible_in_tree() and layer._action.is_visible_in_tree() and layer._times == Vector3i(0, 20, 0), "clear hides title and keeps settings and action bar")
    game.chat._command("title @s reset")
    _check(layer._times == Title.DEFAULT_TIMES, "reset restores 10/70/20 tick defaults")
    game.chat._command("title @s times 0 1 0")
    game.chat._command("title @s title Short")
    await create_timer(0.25).timeout
    _check(not layer._title.is_visible_in_tree(), "one-tick title expires")
    await create_timer(3.1).timeout
    _check(not layer._action.is_visible_in_tree() and not layer.is_processing(), "action bar expires and idle processing stops")
    session.return_to_menu()
    await scene_changed
    await process_frame
    _check(not is_instance_valid(layer), "returning to menu frees world overlay")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("TITLE failures=", failed)
    quit(int(failed > 0))
