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


const ALLOWED := "delegation join succeeded"
const LEFT := "after delegated leave"
const REVOKED := "after explicit deop"
const RECONNECTED := "after delegate reconnect"
const PROTECTED := "protected host and delegate team unchanged"

func _host() -> bool:
    if not _check(manager.host_lan_persistent(SEED, port, ADDRESS, 3) == OK, "host starts owned TLS loopback"):
        return false
    for who in ["a", "b"]:
        _mark(who + ".invite", lan.lan_invite())
    if not await _wait(_world) or not await _wait(func(): return _has("a.id") and _has("b.id") and lan.active_peer_ids().size() == 2):
        return false
    var game := current_scene
    var id_a := _id("a")
    var id_b := _id("b")
    _submit(game, "/team add builders")
    _submit(game, "/team add rivals")
    _submit(game, "/team join builders @s")
    _submit(game, "/team join builders %d" % id_a)
    _mark("before")
    if not await _wait(func(): return _has("a.before")):
        return false
    _submit(game, "/op %d" % id_a)
    _mark("grant")
    if not await _wait(func(): return _has("a.join")):
        return false
    _submit(game, "/tm " + ALLOWED)
    if not _check(await _wait(func(): return _has("b.join")), "actual delegated join routes host team message to B"):
        return false
    _mark("leave")
    if not await _wait(func(): return _has("a.leave")):
        return false
    _submit(game, "/tm " + LEFT)
    if not _check(await _wait(func(): return _has("a.left") and _has("b.left")), "actual delegated leave removes B but not A from recipient set"):
        return false
    _mark("negatives")
    if not await _wait(func(): return _has("a.negatives") and _has("b.negatives")):
        return false
    _submit(game, "/tm " + PROTECTED)
    if not _check(await _wait(func(): return _has("a.protected") and _has("b.protected")) and lan.active_peer_ids().size() == 2,
        "delegated host/self changes, grant, ban and kick have no effect"):
        return false
    _submit(game, "/deop %d" % id_a)
    _mark("revoke")
    if not await _wait(func(): return _has("a.revoked")):
        return false
    _submit(game, "/tm " + REVOKED)
    if not _check(await _wait(func(): return _has("b.revoked")), "revoked helper cannot alter B's team"):
        return false
    _submit(game, "/op %d" % id_a)
    _mark("regrant")
    if not _check(await _wait(func(): return _has("a.disconnected") and lan.active_peer_ids().size() == 1), "delegate disconnects while grant is active"):
        return false
    _mark("rejoin")
    if not _check(await _wait(func(): return _has("a.rejoined") and lan.active_peer_ids().size() == 2), "delegate rejoins same invitation without role"):
        return false
    _submit(game, "/tm " + RECONNECTED)
    if not _check(await _wait(func(): return _has("b.reconnected")), "reconnected formerly delegated guest cannot alter B's team"):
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
    if not await _wait(func(): return _has("before")):
        return false
    if who == "a":
        var id_b := _id("b")
        if not _check(_complete(game, "/tea") != "/team ", "ordinary A cannot complete delegated command"):
            return false
        _submit(game, "/team join builders %d" % id_b)
        _mark("a.before")
        if not await _wait(func(): return _has("grant")):
            return false
        if not _check(await _wait(func(): return lan.local_team_operator()) and not game.lan_admin_allowed(), "delegation enables team operator but not LAN admin"):
            return false
        _submit(game, "/team join builders %d" % id_b)
        await create_timer(1.0).timeout
        _mark("a.join")
        if not await _wait(func(): return _has("leave")):
            return false
        _submit(game, "/team leave %d" % id_b)
        await create_timer(1.0).timeout
        _mark("a.leave")
        if not _check(await _wait(func(): return _contains(game, LEFT)), "A still sees own team's messages after removing B"):
            return false
        _mark("a.left")
        if not await _wait(func(): return _has("negatives")):
            return false
        for cmd in ["/team join rivals @s", "/team join rivals %d" % _id("a"), "/team leave 1", "/team join rivals 1",
            "/team remove builders", "/team add qatest", "/kick %d" % id_b, "/ban %d" % id_b, "/op %d" % id_b, "/deop %d" % id_b]:
            _submit(game, cmd)
            await create_timer(0.70).timeout
        _mark("a.negatives")
        if not _check(await _wait(func(): return _contains(game, PROTECTED)), "protected host and delegate remain teammates"):
            return false
        _mark("a.protected")
        if not await _wait(func(): return _has("revoke")):
            return false
        if not _check(await _wait(func(): return not lan.local_team_operator()), "deop revokes guest permission in live session"):
            return false
        _submit(game, "/team join builders %d" % id_b)
        _mark("a.revoked")
        if not await _wait(func(): return _has("regrant")):
            return false
        if not _check(await _wait(func(): return lan.local_team_operator()), "host can regrant after deop"):
            return false
        game._leave_to_menu()
        if not await _wait(_menu):
            return false
        _mark("a.disconnected")
        if not await _wait(func(): return _has("rejoin")) or manager.join_lan(ADDRESS, port, _invite(who)) != OK or not await _wait(_world):
            return false
        game = current_scene
        if not _check(not lan.local_team_operator(), "rejoined guest has no delegated privilege"):
            return false
        _submit(game, "/team join builders %d" % id_b)
        _mark("a.rejoined")
    else:
        if not _check(await _wait(func(): return _contains(game, ALLOWED)), "B sees real team message after delegated join"):
            return false
        _mark("b.join")
        if not await _wait(func(): return _has("a.left")):
            return false
        await create_timer(1.0).timeout
        if not _check(not _contains(game, LEFT), "B stops receiving after delegated leave"):
            return false
        _mark("b.left")
        if not await _wait(func(): return _has("a.negatives")):
            return false
        if not _check(not lan.local_team_operator(), "A cannot grant the role to guest B"):
            return false
        _submit(game, "/team join builders @s")
        _mark("b.negatives")
        if not await _wait(func(): return _has("a.protected")):
            return false
        await create_timer(0.6).timeout
        if not _check(not _contains(game, PROTECTED), "B was neither promoted nor moved into builders"):
            return false
        _mark("b.protected")
        if not await _wait(func(): return _has("a.revoked")):
            return false
        await create_timer(1.6).timeout
        if not _check(not _contains(game, REVOKED), "B receives nothing after A's revoked attempt"):
            return false
        _mark("b.revoked")
        if not await _wait(func(): return _has("a.rejoined")):
            return false
        await create_timer(1.6).timeout
        if not _check(not _contains(game, RECONNECTED), "B receives nothing after A later reconnects"):
            return false
        _mark("b.reconnected")
    return await _wait(_menu)


func _contains(game: Node, value: String) -> bool:
    if not is_instance_valid(game):
        return false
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
    if args.size() != 4 or args[0] not in ["host", "a", "b"] or not profile.begins_with("/tmp/") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    folder = args[2].simplify_path()
    port = int(args[1])
    if not folder.begins_with("/tmp/cuboterra-lan-op.") or not profile.begins_with(folder + "/") or port < 1024 or port > 65535:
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
        print("FAIL LAN_OP ", args[0])
        _mark("failed")
    print("LAN_OP ", args[0], " checks=", count)
    quit(int(not ok))
