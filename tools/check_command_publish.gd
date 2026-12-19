extends SceneTree
## Opens and cancels real LAN setup in an isolated solo world. Never starts a listener.

const Ids = preload("res://scripts/core/ids.gd")
const CommandPublish = preload("res://scripts/systems/command_publish.gd")
const WORLD := "res://scenes/game_world.tscn"
const SEED := 63147

var total := 0
var errors := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(value: bool, label: String) -> void:
    total += 1
    errors += int(not value)
    print("PASS " if value else "FAIL ", label)


func _wait_scene() -> Node:
    var end := Time.get_ticks_msec() + 40000
    while Time.get_ticks_msec() < end:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == WORLD and current_scene.get("started"):
            return current_scene
        await process_frame
    return null


func _key(code: Key, codepoint := 0) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.physical_keycode = code
    event.unicode = codepoint
    event.pressed = true
    Input.parse_input_event(event)
    await process_frame
    var release := event.duplicate() as InputEventKey
    release.pressed = false
    Input.parse_input_event(release)
    await process_frame


func _submit(game: Node, text: String) -> String:
    await _key(KEY_SLASH, 47)
    if not game.chat.visible or not game.chat.input.has_focus():
        return ""
    game.chat.input.text = text
    await _key(KEY_ENTER)
    return game.chat._entries.back()


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var marker := OS.get_environment("CUBOTERRA_PUBLISH_QA").simplify_path()
    if not marker.get_file().begins_with("publish-qa-") or not profile.begins_with(marker + "/") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA publish source", SEED, Ids.MODE_SURVIVAL, 0, 3, 1.0)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _wait_scene()
    if game == null:
        quit(2)
        return
    var original := FileAccess.get_file_as_bytes(saves.world_path(id).path_join("world.json"))
    var usage: String = game.chat._command("help publish")
    _check(usage.contains("/publish [port]") and usage.contains("without sharing the single-player world"), "help exposes the supported signature")
    for args: String in ["-1", "0", "65536", "22222 true", "12abc", "+44"]:
        _check(game.chat._command("publish " + args).begins_with("Usage:") and not game._command_publish_dialog,
            "invalid port or unsupported syntax leaves world unchanged: " + args)
    _check(game.chat._command("publish 24570", 1).begins_with("Command unavailable") and not game._command_publish_dialog,
        "nested automation may not open setup")
    game.spectator = true
    _check(not CommandPublish.available(game), "spectator cannot use command")
    game.spectator = false
    game.hunger_games = true
    _check(not CommandPublish.available(game), "Hunger Games cannot use command")
    game.hunger_games = false
    game._lan_mode = true
    _check(not CommandPublish.available(game), "already-connected LAN users cannot use command")
    game._lan_mode = false
    var response := await _submit(game, "/minecraft:publish 23456")
    var panel = game._command_publish_dialog
    _check(response == "Separate LAN room setup opened. Your single-player world was not shared." and panel != null and not game.chat.visible and paused
        and not game.player.input_enabled, "slash and Enter open a modal and keep gameplay paused")
    if panel != null:
        _check(panel.host_only and panel._creating and not panel._join_tab.is_visible_in_tree()
            and panel._port.text == "23456" and panel._seed.text == str(SEED)
            and panel._world_picker.get_node_or_null(panel._world_picker.focus_next) == panel._seed,
            "existing host form prefills valid port and seed without exposing the join tab")
        _check(is_instance_valid(panel._publish_scope_notice) and panel._publish_scope_notice.is_visible_in_tree()
            and tr(panel._publish_scope_notice.text).contains("no builds, items, or progress")
            and tr(panel._publish_scope_notice.text).contains("only when you create or reopen"),
            "host confirmation explains separate saves and precisely when networking starts")
        _check(not manager.lan_active() and manager.current_id == id and saves.list_lan_persistent().is_empty()
            and FileAccess.get_file_as_bytes(saves.world_path(id).path_join("world.json")) == original,
            "opening setup neither publishes nor writes the solo world")
        var called: Array[bool] = []
        panel.before_host = func() -> bool:
            called.append(true)
            return false
        panel._port.text = "65536"
        panel._submit.pressed.emit()
        _check(called.is_empty() and not manager.lan_active(), "invalid edits are rejected before the preflight or host action")
        panel._port.text = "23456"
        panel._submit.pressed.emit()
        _check(called.size() == 1 and not manager.lan_active() and not panel._busy and manager.current_id == id
            and panel._status.text.contains("The solo world was not saved."),
            "failed save checkpoint never starts hostname or writes a LAN world")
        await _key(KEY_ESCAPE)
        _check(not game._command_publish_dialog and not paused and game.player.input_enabled and not manager.lan_active(),
            "Escape cancels setup and restores solo controls")
    response = await _submit(game, "/publish")
    panel = game._command_publish_dialog
    _check(response == "Separate LAN room setup opened. Your single-player world was not shared." and panel != null and panel._port.text == "24570",
        "default command opens setup with the original default port")
    if panel != null:
        panel._back.pressed.emit()
    _check(not game._command_publish_dialog and not paused and manager.current_id == id
        and saves.list_lan_persistent().is_empty(), "Back cancels without changing the solo save or publishing")
    root.get_node("Sfx").stop_playback()
    print("PUBLISH CHECKS ", total - errors, "/", total)
    quit(int(errors > 0))
