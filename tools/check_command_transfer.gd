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


func _submit_raw(game: Node, command: String) -> void:
    if not game.chat.visible:
        _press("command_chat")
    game.chat.input.text_submitted.emit(command)


func _fingerprint(path: String) -> Dictionary:
    var contents := {}
    for item: String in DirAccess.get_files_at(path):
        var absolute := path.path_join(item)
        contents[absolute] = FileAccess.get_sha256(absolute)
    for item: String in DirAccess.get_directories_at(path):
        contents.merge(_fingerprint(path.path_join(item)))
    return contents


func _host(role: String, listen_port: int) -> bool:
    var target := role == "destination"
    var seed := SEED + 11 if target else SEED
    if not _check(manager.host_lan_persistent(seed, listen_port, ADDRESS, 3) == OK,
        role + " opens a genuine local TLS room"):
        return false
    if not await _wait(_world) or not _mark(role + ".invite", manager.create_lan_invite()):
        return false
    var game := current_scene
    if target:
        if not _mark("destination.unbound", manager.create_lan_invite()):
            return false
        if not await _wait(func(): return _has("boot.entered") and lan.active_peer_ids().size() == 1):
            return false
        var bound: String = lan.peer_profile_key(lan.active_peer_ids()[0])
        _mark("boot.ack")
        if not await _wait(func(): return _has("boot.ended") and lan.active_peer_ids().is_empty()):
            return false
        var snapshot := _fingerprint(saves.world_path(game.world_id))
        _mark("destination.staged.ready")
        if not await _wait(func(): return _has("guest_refused")):
            return false
        if not _check(lan.active_peer_ids().is_empty() and _fingerprint(saves.world_path(game.world_id)) == snapshot,
            "unbound invite enlists no visitor and writes nothing"):
            return false
        _mark("destination.refusal.ok")
        if not await _wait(func(): return _has("guest_transferred") and lan.active_peer_ids().size() == 1):
            return false
        if not _check(lan.peer_profile_key(lan.active_peer_ids()[0]) == bound,
            "destination accepted the exact profile enrolled by ordinary play"):
            return false
        if not await _wait(func(): return _has("guest_chat") and not lan.active_peer_ids().is_empty()):
            return false
        _submit(game, "/msg %d destination-confirmed" % lan.active_peer_ids()[0])
        if not await _wait(func(): return _has("guest_finished")):
            return false
    else:
        if not await _wait(func(): return _has("guest_origin") and lan.active_peer_ids().size() == 1):
            return false
        if not await _wait(func(): return _has("guest_refused")):
            return false
        if not _check(current_scene == game and lan.active_peer_ids().size() == 1,
            "source host still sees the guest after rejected transfer"):
            return false
        _mark("source.refusal.ok")
        if not _check(await _wait(func(): return _has("guest_transferred") and lan.active_peer_ids().is_empty())
            and current_scene == game, "source only loses that guest; its host world stays running after the successful transfer"):
            return false
        if not await _wait(func(): return _has("guest_finished")):
            return false
    _submit(game, "/stop")
    return await _wait(_menu)


func _open_destination(game: Node, endpoint_port: int, token: String) -> bool:
    _submit(game, "/transfer")
    var pane = game.get("_command_transfer_panel")
    if not is_instance_valid(pane) or not pane.visible or not pane._invite.secret:
        return false
    pane._address.text = ADDRESS
    pane._port.text = str(endpoint_port)
    pane._invite.text = token
    pane._invite.text_changed.emit(token)
    if not _check(game.get("_command_transfer_attempt") == null,
        "typing a masked invitation into the real modal doesn't connect"):
        return false
    pane.get_ok_button().pressed.emit()
    return true


func _guest(other_port: int) -> bool:
    if not await _wait(func(): return _has("source.invite") and _has("destination.invite") and _has("destination.unbound")):
        return false
    var valid_invite := FileAccess.get_file_as_string(folder.path_join("destination.invite"))
    var file := "user://lan_identity.key"
    if manager.join_lan(ADDRESS, other_port, valid_invite) != OK or not await _wait(_world):
        return false
    var fingerprint := FileAccess.get_sha256(file)
    _mark("boot.entered")
    if not await _wait(func(): return _has("boot.ack")):
        return false
    current_scene._leave_to_menu()
    if not await _wait(_menu):
        return false
    _mark("boot.ended")
    if not await _wait(func(): return _has("destination.staged.ready")):
        return false
    var source_invite := FileAccess.get_file_as_string(folder.path_join("source.invite"))
    if manager.join_lan(ADDRESS, port, source_invite) != OK or not await _wait(_world):
        return false
    var before := current_scene
    var before_id := before.get_instance_id()
    var old_peer := root.multiplayer.multiplayer_peer
    _mark("guest_origin")
    var unbound_invite := FileAccess.get_file_as_string(folder.path_join("destination.unbound"))
    _submit(before, "/transfer " + unbound_invite)
    if not _check(not is_instance_valid(before._command_transfer_panel)
        and not unbound_invite in "\n".join(before.chat._history) and not unbound_invite in "\n".join(before.chat._entries),
        "inline invite is rejected and is absent from chat history and transcript"):
        return false
    if not _open_destination(before, other_port, unbound_invite):
        return false
    if not _check(await _wait(func(): return before.get("_command_transfer_attempt") == null)
        and _world() and current_scene == before and root.multiplayer.multiplayer_peer == old_peer,
        "rejected transfer leaves the existing scene and socket unchanged"):
        return false
    _mark("guest_refused")
    if not await _wait(func(): return _has("source.refusal.ok") and _has("destination.refusal.ok")):
        return false
    if not _open_destination(before, other_port, valid_invite):
        return false
    _press("pause")
    if not _check(before.get("_command_transfer_attempt") == null and current_scene == before
            and root.multiplayer.multiplayer_peer == old_peer,
        "Escape during the pending connection leaves the original scene and peer active"):
        return false
    await create_timer(.25).timeout
    if not _open_destination(before, other_port, valid_invite):
        return false
    var reached := await _wait(func() -> bool:
        return _world() and current_scene.get_instance_id() != before_id and int(manager.current_meta.get("seed", 0)) == SEED + 11
    )
    if not _check(reached and manager.current_id == saves.LAN_GUEST_RUNTIME_ID and root.multiplayer.multiplayer_peer != old_peer,
        "native slash command opens the actual destination world from the accepted offer"):
        return false
    var after := current_scene
    if not _check(FileAccess.get_sha256(file) == fingerprint and not DirAccess.dir_exists_absolute("user://lan_sandboxes"),
        "game reuses existing identity without mutable local LAN saves"):
        return false
    _mark("guest_transferred")
    _mark("guest_chat")
    if not _check(await _wait(func(): return "destination-confirmed" in "\n".join(after.chat._entries)),
        "new scene receives the destination's real private message over the adopted connection"):
        return false
    _mark("guest_finished")
    return await _wait(_menu)


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 4 or args[0] not in ["source", "guest", "destination"] or not profile.begins_with("/tmp/cuboterra-command-transfer.") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    folder = args[2].simplify_path()
    port = int(args[1])
    if not folder.begins_with("/tmp/cuboterra-command-transfer.") or not profile.begins_with(folder + "/") or port < 1024 or port > 65535:
        quit(2)
        return
    Engine.max_fps = 25
    root.get_node("Settings").render_distance = 2
    root.get_node("Settings").surface_cache_mb = 128
    root.get_node("Settings").quality = 0
    root.get_node("Settings").set_language("en")
    manager = root.get_node("Game")
    lan = root.get_node("Lan")
    saves = root.get_node("SaveManager")
    var witness_id: String = saves.create_world("Isolated solo witness", SEED, Ids.MODE_SURVIVAL, 2, 3)
    var path: String = saves.world_path(witness_id).path_join("world.json")
    var checksum := FileAccess.get_sha256(path)
    if checksum.is_empty():
        quit(2)
        return
    var other_port := int(args[3])
    if other_port < 1024 or other_port > 65535 or other_port == port:
        quit(2)
        return
    var ok := false
    if args[0] == "source":
        ok = await _host("source", port)
    elif args[0] == "destination":
        ok = await _host("destination", other_port)
    else:
        ok = await _guest(other_port)
    ok = _check(FileAccess.get_sha256(path) == checksum, "isolated solo witness unchanged") and ok
    if not ok:
        print("FAIL COMMAND_TRANSFER ", args[0])
        _mark("failed")
    print("COMMAND_TRANSFER ", args[0], " checks=", count)
    quit(int(not ok))
