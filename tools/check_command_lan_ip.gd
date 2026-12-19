extends SceneTree

const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Moderation = preload("res://scripts/network/lan_moderation_records.gd")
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


func _ip_not_logged(game: Node) -> bool:
    for key: String in [ADDRESS, "127.0.0.255"]:
        if key in game.chat._log.get_parsed_text():
            return false
        for line: String in game.chat._history:
            if key in line:
                return false
    return true


func _host() -> bool:
    if not _check(manager.host_lan_persistent(SEED, port, ADDRESS, 3) == OK, "host starts TLS invite lobby"):
        return false
    var invite: String = lan.lan_invite()
    if not _mark("invite", invite) or not await _wait(_world):
        return false
    var game := current_scene
    var world_id: String = game.world_id
    if not await _wait(func(): return _has("guest_ready") and lan.active_peer_ids().size() == 1):
        return false
    var id: int = lan.active_peer_ids()[0]
    var identity_profile: String = lan.peer_profile_key(id)
    var moderation_file: String = saves.world_path(world_id).path_join(Moderation.FILE)
    var moderation_existed := FileAccess.file_exists(moderation_file)
    var moderation_before := FileAccess.get_sha256(moderation_file) if moderation_existed else ""
    var help := _submit(game, "/help")
    if not _check("/ban-ip" in help and "/pardon-ip" in help, "host help displays IP moderation"):
        return false
    _submit(game, "/ban-ip 127.0.0.255/24")
    if not _check(lan.active_peer_ids().has(id) and _ip_not_logged(game), "invalid network range neither disconnects guest nor leaks address"):
        return false
    _submit_raw(game, "/ minecraft:ban-ip\n" + ADDRESS)
    _submit_raw(game, "/\tMinecraft:ban-ip\r " + ADDRESS)
    if not _check(lan.active_peer_ids().has(id) and _ip_not_logged(game),
        "space, namespace, and malformed CR/LF submissions never echo the raw IPv4 or disconnect"):
        return false
    if not await _wait(func(): return lan.peer_position(id).is_finite()):
        return false
    var feet: Vector3 = lan.peer_position(id)
    var block := _submit(game, "/ban-ip " + ADDRESS)
    if not _check("blocked for this LAN session" in block and await _wait(func(): return lan.active_peer_ids().is_empty()), "actual IP ban disconnects admitted guest"):
        return false
    if not _check(_ip_not_logged(game) and FileAccess.file_exists(moderation_file) == moderation_existed
        and (not moderation_existed or FileAccess.get_sha256(moderation_file) == moderation_before)
        and lan.ban_receipts().is_empty(), "IP ban does not log raw input, persist a ban, or change identity moderation"):
        return false
    var state: Variant = saves.load_lan_state(world_id)
    var saved: Variant = state.players.get(identity_profile, {}).get("pos", []) if state is Dictionary else []
    if not _check(saved is Array and saved.size() == 3 and feet.distance_to(Vector3(saved[0], saved[1], saved[2])) < 0.08,
        "host saves the affected guest position before disconnect"):
        return false
    _mark("banned")
    if not _check(await _wait(func(): return _has("guest_attempted"))
        and lan.active_peer_ids().is_empty() and _world(), "same invite refused before reconnect; host world stays active"):
        return false
    var pardon := _submit(game, "/pardon-ip " + ADDRESS)
    if not _check("block removed" in pardon and _ip_not_logged(game), "pardon input never enters visible chat or command history"):
        return false
    _mark("pardoned")
    if not _check(await _wait(func(): return _has("guest_rejoined") and lan.active_peer_ids().size() == 1)
        and lan.peer_profile_key(lan.active_peer_ids()[0]) == identity_profile
        and lan.ban_receipts().is_empty(), "actual IP pardon lets same legitimate invite and existing identity return"):
        return false
    var next_rule := _submit(game, "/ban-ip 127.0.0.200")
    if not _check("blocked for this LAN session" in next_rule and lan._address_bans.has("127.0.0.200")
        and lan.active_peer_ids().size() == 1, "unmatched additional address is blocked only for this host run"):
        return false
    _submit(game, "/stop")
    return _check(await _wait(_menu) and lan._address_bans.is_empty(), "stop clears an active session-only IP rule")


func _guest() -> bool:
    if not await _wait(func(): return _has("invite")):
        return false
    var invite := FileAccess.get_file_as_string(folder.path_join("invite"))
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world):
        return false
    var game := current_scene
    var guest_help := _submit(game, "/help")
    _submit(game, "/ban-ip " + ADDRESS)
    _submit(game, "/pardon-ip " + ADDRESS)
    if not _check(not "/ban-ip" in guest_help and not "/pardon-ip" in guest_help and _world() and _ip_not_logged(game),
        "guest cannot discover/execute host IP moderation and raw input is hidden"):
        return false
    _mark("guest_ready")
    if not await _wait(_menu) or not await _wait(func(): return _has("banned")):
        return false
    var rejected: Array[String] = []
    lan.session_failed.connect(func(message: String): rejected.append(message), CONNECT_ONE_SHOT)
    var status: Error = manager.join_lan(ADDRESS, port, invite)
    if status == OK and not await _wait(func(): return not rejected.is_empty()):
        return false
    if not _check(not _world() and not manager.lan_active() and _menu() and ADDRESS not in manager.lan_menu_notice,
        "banned client sees no address in denial and never opens world"):
        return false
    _mark("guest_attempted")
    if not await _wait(func(): return _has("pardoned")):
        return false
    if not _check(manager.join_lan(ADDRESS, port, invite) == OK and await _wait(_world), "pardon permits actual client world admission"):
        return false
    _mark("guest_rejoined")
    return await _wait(_menu)


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 3 or args[0] not in ["host", "guest"] or not profile.begins_with("/tmp/cuboterra-lan-ip.") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    folder = args[2].simplify_path()
    port = int(args[1])
    if not folder.begins_with("/tmp/cuboterra-lan-ip.") or not profile.begins_with(folder + "/") or port < 1024 or port > 65535:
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
    var ok := await _host() if args[0] == "host" else await _guest()
    ok = _check(FileAccess.get_sha256(path) == checksum, "isolated solo witness unchanged") and ok
    if not ok:
        print("FAIL LAN_IP ", args[0])
        _mark("failed")
    print("LAN_IP ", args[0], " checks=", count)
    quit(int(not ok))
