extends SceneTree

const Bar = preload("res://scripts/systems/command_bossbar.gd")
var failed := 0
var game: Node


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failed += int(not ok)


func _panel():
    return game.hud.get_node_or_null(Bar.NODE_NAME)


func _wait_world() -> bool:
    var until := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            game = current_scene
            return true
        await process_frame
    return false


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var id: String = saves.create_world("Boss bar QA", 121126, 0, 0, 2)
    if not session.start_world(id) or not await _wait_world():
        quit(2)
        return
    Bar.restore(game)
    _check(_panel() == null and game.chat._command("bossbar list") == "No custom boss bars.", "old/empty world has no bar")
    _check(game.chat._command("bossbar add Broken:ID no").begins_with("Invalid") and not game.meta.has(Bar.SAVE_KEY), "invalid ID is rejected without metadata")
    _check(game.chat._command("bossbar add cuboterra:gate {text:'Gate charge'}").begins_with("Boss bar cuboterra:gate created"), "add accepts literal SNBT")
    _check(game.chat._command("bossbar add cuboterra:gate Other") == "Boss bar cuboterra:gate already exists." and _panel() == null, "duplicate rejected and new bars start untargeted")
    _check(game.chat._command("bossbar list") == "Custom boss bars: cuboterra:gate.", "list reports canonical ID")
    game.chat._command("bossbar set cuboterra:gate max 200")
    game.chat._command("bossbar set cuboterra:gate value 73")
    game.chat._command("bossbar set cuboterra:gate style notched_10")
    game.chat._command("bossbar set cuboterra:gate color green")
    _check(game.chat._command("bossbar set cuboterra:gate max 0").begins_with("Enter a value") and game.chat._command("bossbar get cuboterra:gate max").ends_with("200."), "invalid max leaves valid prior maximum")
    game.chat._command("bossbar set cuboterra:gate players @s")
    await process_frame
    await process_frame
    _check(_panel() != null and _panel().is_visible_in_tree(), "targeted bar is present in world's real HUD")
    if _panel() != null:
        var meter = _panel().get_child(0).get_child(1)
        _check(meter.value == 73 and meter.max_value == 200 and meter.segments == 10 and meter.get_rect().size.y > 0, "meter lays out value, max and style")
    game.chat._command("bossbar set cuboterra:gate visible false")
    _check(_panel() == null and game.chat._command("bossbar get cuboterra:gate players").ends_with("you."), "hidden bar retains its local target")
    game.chat._command("bossbar set cuboterra:gate visible true")
    game.chat._command("bossbar set cuboterra:gate players")
    _check(_panel() == null and game.chat._command("bossbar get cuboterra:gate players").ends_with("no players."), "empty players clears target")
    game.chat._command('bossbar set cuboterra:gate name {"text":"Ponte"}')
    game.chat._command("bossbar set cuboterra:gate players @p")
    _check(_panel().get_child(0).get_child(0).text == "Ponte", "name changes actual visible label and remains literal")
    _check(game.save_game(), "normal save commits bar metadata")
    session.return_to_menu()
    await scene_changed
    if not session.start_world(id) or not await _wait_world():
        quit(2)
        return
    Bar.restore(game)
    await process_frame
    _check(_panel() != null and game.meta[Bar.SAVE_KEY]["cuboterra:gate"].name == "Ponte" and game.chat._command("bossbar get cuboterra:gate value").ends_with("73."), "reopened world restores progress, name and target")
    _check(game.chat._command("bossbar remove cuboterra:gate") == "Boss bar cuboterra:gate removed." and _panel() == null and not game.meta.has(Bar.SAVE_KEY), "remove cleans HUD and world metadata")
    var clean := Bar._read({"bad id": {"name": "X"}, "test:c": {"name": "C", "max": -2, "value": 1.5, "players": 0, "color": []}})
    _check(clean.size() == 1 and clean["test:c"].max == 1 and clean["test:c"].color == "white", "malformed saved data is bounded and filtered")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("BOSSBAR failures=", failed)
    quit(int(failed > 0))
