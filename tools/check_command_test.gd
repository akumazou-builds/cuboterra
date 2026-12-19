extends SceneTree
## Actual chat submission in a disposable world. Probes themselves only
## construct their own crafting slots and VoxelChunk in memory.

const Ids = preload("res://scripts/core/ids.gd")
const GameTests = preload("res://scripts/systems/command_test.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _open_world(id: String) -> Node:
    if not root.get_node("Game").start_world(id):
        return null
    var deadline := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < deadline:
        if (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
                and current_scene.get("started") and current_scene.get("world_id") == id):
            return current_scene
        await process_frame
    return null


func _key(code: Key, codepoint := 0) -> void:
    var press := InputEventKey.new()
    press.keycode = code
    press.physical_keycode = code
    press.unicode = codepoint
    press.pressed = true
    Input.parse_input_event(press)
    await process_frame
    var released := press.duplicate() as InputEventKey
    released.pressed = false
    Input.parse_input_event(released)
    await process_frame


func _submit(game: Node, text: String) -> bool:
    if game.chat.visible:
        game.chat.close()
    await _key(KEY_SLASH, 47)
    if not game.chat.visible or not game.chat.input.has_focus():
        return false
    game.chat.input.text = text
    await _key(KEY_ENTER)
    return true


func _summary_matches(text: String, id: String, pass_n: int, count: int, fail_n: int) -> bool:
    var line := text.get_slice("\n", 0)
    var prefix := "Test %s: %d/%d passed, %d failed · " % [id, pass_n, count, fail_n]
    if not line.begins_with(prefix) or not line.ends_with(" µs."):
        return false
    var micros := line.trim_prefix(prefix).trim_suffix(" µs.")
    return micros.is_valid_int() and int(micros) >= 0


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("GameTest QA", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game := await _open_world(id)
    if game == null:
        quit(2)
        return
    var chat = game.chat
    var help: String = chat._command("help test")
    _check(help.contains(GameTests.USAGE) and help.contains("Isolated in-memory tests:")
        and help.contains("fails on purpose") and help.contains("cuboterra:chunk_column"), "/help test exposes curated registry and deliberate failure")
    _check(await _submit(game, "/minecraft:test run cuboterra:craft_sticks 3") and not chat.visible
        and _summary_matches(chat._entries.back(), "cuboterra:craft_sticks", 3, 3, 0)
        and game.hud._msg_box.get_child(-1).text == chat._entries.back(),
        "real slash/Enter invokes native matching and consumption three times, with measured elapsed time")
    _check(_summary_matches(chat._command("test run cuboterra:craft_full_cursor"), "cuboterra:craft_full_cursor", 1, 1, 0),
        "native crafting refuses an output on the capped cursor without consuming either plank")
    _check(_summary_matches(chat._command("test run cuboterra:chunk_column 4"), "cuboterra:chunk_column", 4, 4, 0),
        "real chunk soft/hard/occupied height recomputation, at the upper repeat limit")
    _check(await _submit(game, "/test run cuboterra:diagnostic_failure 2") and chat.visible
        and _summary_matches(chat._entries.back(), "cuboterra:diagnostic_failure", 0, 2, 2)
        and chat._entries.back().contains("First failure (run 1) · stick count: expected 5, got 4."),
        "deliberate wrong assertion fails natively and shows measured counts plus expected and actual")
    chat.close()
    for count in ["0", "5", "200", "2.0", "-1", "no"]:
        _check(chat._command("test run cuboterra:craft_sticks " + count).contains("must be 1 to 4"),
            "rejects a repeat count outside the bounded registry: " + count)
    _check(chat._command("test run user://test.gd").contains("Unknown test")
        and chat._command("test run #cuboterra:suite").contains("Unknown test")
        and chat._command("test run cuboterra:craft_sticks 1 false").begins_with("Usage:"),
        "no external script, grouped selector, or unsupported Java parameters")
    _check(GameTests.run_probe("fake", 1).is_empty() and GameTests.run_probe("cuboterra:craft_sticks", 32).is_empty(),
        "direct native harness also rejects unknown tests and oversized counts")

    var state: Dictionary = game.meta.duplicate(true)
    var packing: Array = game.inventory.serialize()
    var actor_count: int = game.mobs.animals.size() + game.mobs.mobs.size()
    var revision: int = game.world.terrain_revision
    var chunks: Array = game.world.chunks.keys()
    var player_at: Vector3 = game.player.global_position
    var world_root: String = saves.world_path(id)
    var json_files: Array[String] = ["world.json", "world.json.bak", "entities.json"]
    var before: Array[String] = []
    for file in json_files:
        before.append(FileAccess.get_sha256(world_root.path_join(file)) if FileAccess.file_exists(world_root.path_join(file)) else "")
    for name: String in GameTests.IDS:
        chat._command("test run " + name + " 4")
    var after: Array[String] = []
    for file in json_files:
        after.append(FileAccess.get_sha256(world_root.path_join(file)) if FileAccess.file_exists(world_root.path_join(file)) else "")
    _check(game.meta == state and before == after and game.inventory.serialize() == packing
        and actor_count == game.mobs.animals.size() + game.mobs.mobs.size() and chunks == game.world.chunks.keys()
        and revision == game.world.terrain_revision and player_at == game.player.global_position,
        "all tests at upper bound leave live state, entities, terrain and saved files unchanged")
    game._lan_mode = true
    _check(chat._command("test run cuboterra:craft_sticks").contains("single-player"), "LAN gated")
    game._lan_mode = false
    game.hunger_games = true
    game.spectator = true
    _check(chat._command("test run cuboterra:craft_sticks").contains("unavailable"), "Hunger Games spectator gated")
    game.hunger_games = false
    game.spectator = false
    for pair in [["pt_BR","Primeira falha"],["es","Primer fallo"],["zh_CN","首次失败"]]:
        TranslationServer.set_locale(pair[0])
        await process_frame
        await process_frame
        _check(chat._command("test run cuboterra:diagnostic_failure").contains(pair[1]), "diagnostics localized: " + pair[0])
    TranslationServer.set_locale("en")
    await process_frame
    await process_frame
    root.get_node("Game").return_to_menu()
    await scene_changed
    await process_frame
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.28).timeout
    print("GAMETEST CHECKS ", checks - failures, "/", checks)
    quit(int(failures > 0))
