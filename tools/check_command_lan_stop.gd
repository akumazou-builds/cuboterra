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


func _submit(game: Node, command: String) -> String:
    if not game.chat.visible:
        _press("command_chat")
    if not game.chat.visible:
        return ""
    game.chat.input.text = command
    game.chat.input.text_submitted.emit(game.chat.input.text)
    return game.chat._entries.back()


func _invite(name: String) -> String:
    return FileAccess.get_file_as_string(folder.path_join(name))


func _publish_invites(stage: String) -> bool:
    var first: String = lan.lan_invite()
    var second: String = lan.lan_invite()
    return not first.is_empty() and not second.is_empty() and _mark(stage + ".a", first) and _mark(stage + ".b", second)


func _place_one(game: Node) -> bool:
    var actor: Node3D = game.player
    if not await _wait(func(): return actor.body.on_floor):
        return false
    await create_timer(0.5).timeout
    var center := Vector3i(actor.position.floor())
    var before: int = game.lan_stock()
    for x in range(-3, 4):
        for z in range(-3, 4):
            if Vector2(x, z).length() < 1.7:
                continue
            for y in range(-2, 3):
                var target := center + Vector3i(x, y, z)
                if game.request_lan_build(target, Ids.PLANKS):
                    await create_timer(0.5).timeout
                    if game.lan_stock() == before - 1:
                        return true
                    if _has("failed"):
                        return false
    return false


func _profile_matches(game: Node, data: Dictionary) -> bool:
    var actor: Node3D = game.player
    var pos: Array = data.get("pos", [])
    return pos.size() == 3 and actor.position.distance_to(Vector3(pos[0], pos[1], pos[2])) < .6 \
        and absf(wrapf(actor.rotation.y - float(data.get("yaw", 99)), -PI, PI)) < .1 \
        and game.lan_stock() == int(data.get("planks", -1))


func _host() -> bool:
    if not _check(manager.host_lan_persistent(SEED, port, ADDRESS, 3) == OK, "host opens loopback TLS with two guest slots"):
        return false
    if not _publish_invites("initial") or not await _wait(_world):
        return false
    var game := current_scene
    if not _check(await _wait(func(): return _has("a.ready") and _has("b.ready") and lan.active_peer_ids().size() == 2),
        "two distinct live guests spend from their stock"):
        return false
    if not _check(await _place_one(game) and game.lan_stock() == 63, "host spends from native LAN stock"):
        return false
    game.player.rotation.y = 1.25
    _submit(game, "/stop unexpected")
    if not _check(lan.active_peer_ids().size() == 2 and not game._leaving, "stop takes no arguments"):
        return false

    var world_id: String = game.world_id
    var journal: String = saves.world_path(world_id).path_join("lan_edits.bin")
    var moved := journal + ".qa_hold"
    if DirAccess.rename_absolute(journal, moved) != OK:
        return false
    var denied := _submit(game, "/stop")
    var restored := DirAccess.rename_absolute(moved, journal) == OK
    if not _check(restored and not game._leaving and lan.active_peer_ids().size() == 2 and manager.lan_active()
        and denied == TranslationServer.translate("Não foi possível salvar a sessão. Ela continua aberta."),
        "failed checkpoint leaves two guests connected and reports reversible refusal"):
        return false
    _mark("watch_request")
    if not await _wait(func(): return _has("watch_ready")):
        return false
    var guests := {}
    for id: int in lan.active_peer_ids():
        var key: String = lan.peer_profile_key(id)
        var feet: Vector3 = game._lan_avatar_positions.get(id, Vector3.INF)
        if key.is_empty() or not feet.is_finite():
            return false
        guests[key] = feet
    _submit(game, "/stop")
    if not _check(await _wait(_menu) and _has("watch_ready"), "valid stop closes native session and returns host to menu"):
        return false
    _mark("checkpoint_done")
    if not _check(current_scene._toast.text == TranslationServer.translate("Sessão LAN salva e encerrada."),
        "menu toast confirms success after chat is freed"):
        return false
    var saved: Variant = saves.load_lan_state(world_id)
    if not saved is Dictionary or not _check(saved.players.size() == 3 and saved.edits.size() == 12,
        "disk contains all three profiles and the three real placed blocks"):
        return false
    for key: String in guests:
        var p: Array = saved.players[key].pos
        var from_disk := Vector3(p[0], p[1], p[2])
        if not _check(from_disk.distance_to(guests[key]) < .15 and int(saved.players[key].planks) == 63,
            "guest checkpoint contains last accepted pose and stock"):
            return false
    if not _check(absf(float(saved.players.host.yaw) - 1.25) < .05 and int(saved.players.host.planks) == 63,
        "host checkpoint contains orientation and stock"):
        return false
    if not await _wait(func(): return _has("a.closed") and _has("b.closed")):
        return false
    if manager.host_lan_persistent(SEED, port, ADDRESS, 3, world_id) != OK or not _publish_invites("reopen") or not await _wait(_world):
        return false
    game = current_scene
    if not _check(_profile_matches(game, saved.players.host), "host reopens with saved pose and stock") \
            or not await _wait(func(): return _has("a.rejoined") and _has("b.rejoined")):
        return false
    _submit(game, "/stop")
    return await _wait(_menu)


func _guest(who: String) -> bool:
    var name := "initial." + who
    if not await _wait(func(): return _has(name)):
        return false
    if manager.join_lan(ADDRESS, port, _invite(name)) != OK or not await _wait(_world):
        return false
    var game := current_scene
    _press("command_chat")
    var denied: String = game.chat._command("stop")
    if not _check(not game.chat.visible and not game.lan_admin_allowed() and manager.lan_active()
        and denied == TranslationServer.translate("Comandos de mundo só funcionam no modo solo."),
        "guest cannot open admin chat or stop LAN"):
        return false
    if who == "b" and not await _wait(func(): return _has("a.ready")):
        return false
    if not _check(await _place_one(game), "guest spends real stock via native terrain request"):
        return false
    var actor: Node3D = game.player
    actor.rotation.y = 0.7 if who == "a" else -0.7
    var at := actor.position
    var own := {"pos": [at.x, at.y, at.z], "yaw": actor.rotation.y, "planks": game.lan_stock()}
    await create_timer(0.4).timeout
    if not _mark(who + ".ready") or not await _wait(_menu):
        return false
    if not _check(not manager.lan_active() and not DirAccess.dir_exists_absolute("user://lan_sandboxes"),
        "host stop shuts down guest and leaves guest save namespace untouched"):
        return false
    _mark(who + ".closed")
    name = "reopen." + who
    if not await _wait(func(): return _has(name)):
        return false
    if manager.join_lan(ADDRESS, port, _invite(name)) != OK or not await _wait(_world):
        return false
    if not _check(_profile_matches(current_scene, own), "guest reopens same profile with saved pose and 63 planks"):
        return false
    _mark(who + ".rejoined")
    return await _wait(_menu)


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 3 or args[0] not in ["host", "a", "b"] or not profile.begins_with("/tmp/") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    folder = args[2].simplify_path()
    port = int(args[1])
    if not folder.begins_with("/tmp/cuboterra-lan-stop.") or not profile.begins_with(folder + "/") or port < 1024 or port > 65535:
        quit(2)
        return
    manager = root.get_node("Game")
    lan = root.get_node("Lan")
    saves = root.get_node("SaveManager")
    var witness_id: String = saves.create_world("Isolated solo witness", SEED, Ids.MODE_SURVIVAL, 2, 3)
    var path: String = saves.world_path(witness_id).path_join("world.json")
    var checksum := FileAccess.get_sha256(path)
    if checksum.is_empty():
        quit(2)
        return
    var ok := await _host() if args[0] == "host" else await _guest(args[0])
    ok = _check(FileAccess.get_sha256(path) == checksum, "isolated solo witness unchanged") and ok
    if not ok:
        print("FAIL LAN_STOP ", args[0])
        _mark("failed")
    print("LAN_STOP ", args[0], " checks=", count)
    quit(int(not ok))
