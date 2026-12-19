extends SceneTree

const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const ADDRESS := "127.0.0.1"
var folder := ""
var port := 0
var manager: Node
var saves: Node
var lan: Node
var count := 0


func _initialize() -> void:
    _run.call_deferred()


func _mark(name: String, value: String = "ok") -> bool:
    return Storage.atomic_write_bytes(folder.path_join(name), value.to_utf8_buffer())


func _has(name: String) -> bool:
    return FileAccess.file_exists(folder.path_join(name))


func _wait(probe: Callable) -> bool:
    var until := Time.get_ticks_msec() + 25000
    while Time.get_ticks_msec() < until and not _has("failed"):
        if probe.call():
            return true
        await process_frame
    return false


func _check(ok: bool, label: String) -> bool:
    count += int(ok)
    print("PASS " if ok else "FAIL ", label)
    if not ok:
        _mark("failed", label)
    return ok


func _world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path.ends_with("/game_world.tscn") and current_scene.started


func _menu() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path.ends_with("/main_menu.tscn") and not manager.lan_active()


func _press(action: StringName) -> void:
    var input_event := InputEventAction.new()
    input_event.action = action
    input_event.pressed = true
    root.push_input(input_event)
    var released := input_event.duplicate() as InputEventAction
    released.pressed = false
    root.push_input(released)


func _complete(game: Node, partial: String) -> String:
    if not game.chat.visible:
        _press("command_chat")
    game.chat.input.text = partial
    var tab := InputEventKey.new()
    tab.keycode = KEY_TAB
    tab.pressed = true
    root.push_input(tab)
    var buffer: String = game.chat.input.text
    _press("pause")
    return buffer


func _submit(game: Node, command: String) -> String:
    if not game.chat.visible:
        _press("command_chat")
    if not game.chat.visible:
        return ""
    game.chat.input.text = command
    game.chat.input.text_submitted.emit(game.chat.input.text)
    return game.chat._entries.back()


const HOST_MSG := "host builders only [b]olá 界[/b]"
const A_MSG := "A builders only"
const C_MSG := "C rival only"
const DM_MSG := "private after teams"
const LEFT_MSG := "after B leaves"
const REJOIN_MSG := "before B disconnect"
const AFTER_MSG := "after B reconnect without stale membership"

func _host() -> bool:
    if not _check(manager.host_lan_persistent(SEED, port, ADDRESS, 4) == OK, "host starts owned TLS loopback"):
        return false
    for who in ["a", "b", "c"]:
        _mark(who + ".invite", lan.lan_invite())
    if not await _wait(_world) or not await _wait(func(): return _has("a.id") and _has("b.id") and _has("c.id") and lan.active_peer_ids().size() == 3):
        return false
    var game := current_scene
    if not _check(lan.has_method("local_team_chat_allowed"), "team API exists"):
        return false
    var journal: String = saves.world_path(game.world_id).path_join("lan_edits.bin")
    var before := FileAccess.get_sha256(journal)
    _submit(game, "/team add builders")
    _submit(game, "/team add rivals")
    _submit(game, "/team join builders @s")
    _submit(game, "/team join builders %d" % _id("a"))
    _submit(game, "/team join builders %d" % _id("b"))
    _submit(game, "/team join rivals %d" % _id("c"))
    _mark("ready")
    if not await _wait(func(): return _has("a.ready") and _has("b.ready") and _has("c.ready")):
        return false
    _submit(game, "/tm " + HOST_MSG)
    if not _check(await _wait(func(): return _contains(game, HOST_MSG) and _contains(game, A_MSG) and _has("c.sent")),
        "host sees own message and A team message") or not _check(not _contains(game, C_MSG), "host never sees rivals team message"):
        return false
    if not await _wait(func(): return _has("a.checked") and _has("b.checked") and _has("c.checked")):
        return false
    if not _check(not before.is_empty() and FileAccess.get_sha256(journal) == before, "team chat did not change the persistent LAN edit journal before any disconnect"):
        return false
    _submit(game, "/team leave %d" % _id("b"))
    await create_timer(1.1).timeout
    _submit(game, "/teammsg " + LEFT_MSG)
    if not await _wait(func(): return _has("a.left") and _has("b.left") and _has("c.left")):
        return false
    _submit(game, "/team join builders %d" % _id("b"))
    await create_timer(1.1).timeout
    _submit(game, "/teammsg " + REJOIN_MSG)
    if not _check(await _wait(func(): return _has("b.disconnected") and lan.active_peer_ids().size() == 2), "B legitimately disconnects after a delivered team message"):
        return false
    _mark("b.rejoin")
    if not _check(await _wait(func(): return _has("b.rejoined") and lan.active_peer_ids().size() == 3), "B reconnects on original invitation"):
        return false
    _submit(game, "/teammsg " + AFTER_MSG)
    if not await _wait(func(): return _has("a.after") and _has("b.after") and _has("c.after")):
        return false
    if not _check(await _wait(func(): return _contains(game, DM_MSG)), "private DM still reaches host"):
        return false
    _submit(game, "/team remove builders")
    _submit(game, "/teammsg removed builders must not deliver")
    if not _check(not _contains(game, "removed builders must not deliver"), "removed team no longer routes at host"):
        return false
    _mark("removed")
    if not await _wait(func(): return _has("a.removed")):
        return false
    _submit(game, "/stop")
    return await _wait(_menu)


func _guest(who: String) -> bool:
    if not await _wait(func(): return _has(who + ".invite")):
        return false
    if manager.join_lan(ADDRESS, port, _invite(who)) != OK or not await _wait(_world):
        return false
    var game := current_scene
    _mark(who + ".id", str(lan.get_multiplayer().get_unique_id()))
    if not await _wait(func(): return _has("ready")):
        return false
    if not _check(lan.local_team_chat_allowed() and not game.lan_admin_allowed(),
        "guest has team chat capability but not LAN management"):
        return false
    _mark(who + ".ready")
    if who == "a":
        if not _check(await _wait(func(): return _contains(game, HOST_MSG)) and HOST_MSG in game.chat._log.get_parsed_text()
            and not game.chat._log.bbcode_enabled, "team receives literal UTF-8 / BBCode text"):
            return false
        await create_timer(1.1).timeout
        _submit(game, "/teammsg " + A_MSG)
    elif who == "c":
        _submit(game, "/tm " + C_MSG)
        if not _check(await _wait(func(): return _contains(game, C_MSG)), "rival sees own team message"):
            return false
        _mark("c.sent")
    if not await _wait(func(): return _has("c.sent")):
        return false
    var member := who != "c"
    if member and not await _wait(func(): return _contains(game, A_MSG)):
        return false
    await create_timer(1.0).timeout
    if not _check((_contains(game, HOST_MSG) == member) and (_contains(game, A_MSG) == member)
        and (_contains(game, C_MSG) != member), "only same-team routes are visible"):
        return false
    _mark(who + ".checked")
    if who == "a":
        if not _check(await _wait(func(): return _contains(game, LEFT_MSG)), "A gets post-leave message"):
            return false
        _mark("a.left")
    else:
        if not await _wait(func(): return _has("a.left")):
            return false
        await create_timer(1.0).timeout
        if not _check(not _contains(game, LEFT_MSG), "post-leave message stays private"):
            return false
        _mark(who + ".left")
    if who == "b":
        if not _check(await _wait(func(): return _contains(game, REJOIN_MSG)), "re-enrolled B receives team traffic"):
            return false
        await create_timer(1.1).timeout
        _submit(game, "/msg host " + DM_MSG)
        await create_timer(1.1).timeout
        game._leave_to_menu()
        if not await _wait(_menu):
            return false
        _mark("b.disconnected")
        if not await _wait(func(): return _has("b.rejoin")) or manager.join_lan(ADDRESS, port, _invite(who)) != OK or not await _wait(_world):
            return false
        game = current_scene
        _mark("b.rejoined")
    if who == "a":
        if not _check(await _wait(func(): return _contains(game, AFTER_MSG)) and not _contains(game, DM_MSG), "A receives post-reconnect team message but no DM"):
            return false
        _mark("a.after")
    else:
        if not await _wait(func(): return _has("a.after")):
            return false
        await create_timer(1.0).timeout
        if not _check(not _contains(game, AFTER_MSG) and not _contains(game, DM_MSG), "outsider or stale reconnect sees neither team traffic nor DM"):
            return false
        _mark(who + ".after")
    if who == "a":
        if not await _wait(func(): return _has("removed")):
            return false
        _submit(game, "/tm removed team membership must not deliver")
        await create_timer(1.0).timeout
        if not _check(not _contains(game, "removed team membership must not deliver"), "old member cannot route after team removal"):
            return false
        _mark("a.removed")
    return await _wait(_menu)


func _contains(game: Node, value: String) -> bool:
    for line: String in game.chat._entries:
        if value in line:
            return true
    return false


func _id(name: String) -> int:
    return int(FileAccess.get_file_as_string(folder.path_join(name + ".id")))


func _invite(name: String) -> String:
    return FileAccess.get_file_as_string(folder.path_join(name + ".invite"))


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 4 or args[0] not in ["host", "a", "b", "c"] or not profile.begins_with("/tmp/") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    folder = args[2].simplify_path()
    port = int(args[1])
    if not folder.begins_with("/tmp/cuboterra-lan-team.") or not profile.begins_with(folder + "/") or port < 1024 or port > 65535:
        quit(2)
        return
    Engine.max_fps = 25
    root.get_node("Settings").render_distance = 2
    root.get_node("Settings").surface_cache_mb = 128
    root.get_node("Settings").quality = 0
    manager = root.get_node("Game")
    lan = root.get_node("Lan")
    saves = root.get_node("SaveManager")
    var ok := await _host() if args[0] == "host" else await _guest(args[0])
    if not ok:
        print("FAIL LAN_TEAM ", args[0])
        _mark("failed")
    print("LAN_TEAM ", args[0], " checks=", count)
    quit(int(not ok))
