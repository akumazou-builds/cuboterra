extends SceneTree
## Real solo and secure host worlds; no external server and no mock coordinator.

const ADDRESS := "127.0.0.1"
var _checks := 0
var _failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> void:
    _checks += 1
    _failures += int(not ok)
    print("PASS " if ok else "FAIL ", title)


func _wait(predicate: Callable) -> bool:
    var deadline := Time.get_ticks_msec() + 25000
    while Time.get_ticks_msec() < deadline:
        if predicate.call():
            return true
        await process_frame
    return false


func _world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path.ends_with("/game_world.tscn") and current_scene.started


func _submit(game: Node, text: String) -> String:
    game.chat.open("")
    game.chat.input.text_submitted.emit(text)
    var reply: String = game.chat._entries.back()
    if game.chat.visible:
        game.chat.close()
    return reply


func _complete(game: Node, partial: String) -> String:
    game.chat.open(partial)
    game.chat._complete_command()
    var buffer: String = game.chat.input.text
    game.chat.close()
    return buffer


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 1 or not profile.begins_with("/tmp/cuboterra-transfer-chat.") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var port := int(args[0])
    if port < 1024 or port > 65535:
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var settings := root.get_node("Settings")
    settings.quality = 0
    settings.surface_cache_mb = 128
    var id: String = saves.create_world("Solo command transfer privacy", 1557406479, 0, 2, 2)
    if not manager.start_world(id) or not await _wait(_world):
        quit(2)
        return
    var game := current_scene
    _check(_complete(game, "/transf") == "/transf" and not "/transfer" in _submit(game, "/help transfer"),
        "solo chat never discovers transfer")
    _submit(game, "/transfer " + ADDRESS)
    _submit(game, "/execute if loaded ~ ~ ~ run transfer " + ADDRESS)
    _check(not ADDRESS in " ".join(game.chat._history) and not ADDRESS in " ".join(game.chat._entries)
        and not manager.lan_active(), "solo direct and nested attempts do not echo, save or connect")
    manager.return_to_menu()
    if not await _wait(func(): return is_instance_valid(current_scene) and current_scene.scene_file_path.ends_with("/main_menu.tscn")):
        quit(2)
        return
    if manager.host_lan_persistent(1557406479, port, ADDRESS, 2) != OK or not await _wait(_world):
        quit(2)
        return
    game = current_scene
    var actual_invite: String = manager.create_lan_invite()
    if actual_invite.is_empty():
        quit(2)
        return
    _check(_complete(game, "/transf") == "/transf" and not "/transfer" in _submit(game, "/help")
        and not "/transfer" in _submit(game, "/help minecraft:transfer"), "secure LAN host cannot discover transfer")
    _submit(game, "/transfer")
    _submit(game, "/Minecraft:TRANSFER " + ADDRESS + " " + str(port) + " " + actual_invite)
    _submit(game, "/transfer\r\n" + actual_invite)
    _submit(game, "/ transfer " + actual_invite)
    _submit(game, "/execute if loaded ~ ~ ~ run minecraft:transfer " + actual_invite)
    _submit(game, "/return run transfer" + String.chr(0x00a0) + actual_invite)
    _check(not actual_invite.left(26) in " ".join(game.chat._history)
        and not actual_invite.left(26) in " ".join(game.chat._entries)
        and not ADDRESS in " ".join(game.chat._entries) and manager.lan_active()
        and game.lan_admin_allowed(), "host stays in the same world; malformed, namespaced, and nested invites never echo or enter history")
    var before: Array[String] = game.chat._entries.duplicate()
    game.chat._command("minecraft:transfer")
    _check(game.chat._entries == before and manager.lan_active(), "direct dispatcher never opens or logs transfer")
    game.chat.open("/stop")
    game.chat.input.text_submitted.emit("/stop")
    if not await _wait(func(): return not manager.lan_active()):
        quit(2)
        return
    print("TRANSFER_CHAT_PRIVACY checks=", _checks, " failures=", _failures)
    quit(int(_failures > 0))
