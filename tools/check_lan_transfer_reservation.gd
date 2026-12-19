extends SceneTree

const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Admission = preload("res://scripts/network/lan_transfer_admission.gd")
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
    var seed := SEED + 11 if role == "destination" else SEED
    if role == "destination" and not lan.enable_transfer_admission_for_next_host():
        return false
    if not _check(manager.host_lan_persistent(seed, listen_port, ADDRESS, 3) == OK, role + " starts real TLS loopback host"):
        return false
    if not await _wait(_world) or not _mark(role + ".invite", lan.lan_invite()):
        return false
    var game := current_scene
    var initial_transport: int = root.multiplayer.multiplayer_peer.get_instance_id()
    if role == "source":
        if not await _wait(func(): return _has("guest_joined") and lan.active_peer_ids().size() == 1):
            return false
        var guest: int = lan.active_peer_ids()[0]
        var key: String = lan.peer_profile_key(guest)
        var leaves: Array[int] = []
        lan.remote_left.connect(func(id: int): leaves.append(id))
        if not await _wait(func(): return _has("guest_finished")):
            return false
        if not _check(current_scene == game and root.multiplayer.multiplayer_peer.get_instance_id() == initial_transport
            and lan.active_peer_ids() == PackedInt32Array([guest]) and lan.peer_profile_key(guest) == key and leaves.is_empty(),
            "source scene, transport, connection identity and live guest unchanged"):
            return false
    else:
        if not _mark("destination.unbound", lan.lan_invite()):
            return false
        _mark("destination.ready")
        if not await _wait(func(): return _has("boot.entered") and lan.active_peer_ids().size() == 1):
            return false
        var boot_guest: int = lan.active_peer_ids()[0]
        var boot_key: String = FileAccess.get_file_as_string(folder.path_join("destination.profile"))
        if not _check(not boot_key.is_empty() and lan.peer_profile_key(boot_guest) == boot_key
            and await _wait(func(): return lan.peer_position(boot_guest).is_finite()),
            "destination first binds that invite through an ordinary admitted guest"):
            return false
        _mark("boot.ack")
        if not await _wait(func(): return _has("boot.ended") and lan.active_peer_ids().is_empty()):
            return false
        var before := _fingerprint(saves.world_path(game.world_id))
        var profiles: Dictionary = lan._player_profiles.duplicate(true)
        var bindings: Dictionary = lan._invite_bindings.duplicate(true)
        _mark("destination.staged.ready")
        if not await _wait(func(): return _has("guest_preview")):
            return false
        if not _check(lan._staged_reservations.size() == 1 and lan.active_peer_ids().is_empty()
            and lan._invite_bindings == bindings and lan._player_profiles == profiles
            and _fingerprint(saves.world_path(game.world_id)) == before,
            "preview reserves only socket, without destination roster, invite/profile mutation or save"):
            return false
        _mark("destination.preview.ack")
        if not await _wait(func(): return _has("guest_preview_cancel") and lan._staged_reservations.is_empty() and lan._pending.is_empty()):
            return false
        if not _check(lan.active_peer_ids().is_empty() and lan._invite_bindings == bindings
            and _fingerprint(saves.world_path(game.world_id)) == before, "cancel before confirmation frees reservation with no admission"):
            return false
        _mark("destination.cancel.ack")
        if not await _wait(func(): return _has("guest_offered") and lan.active_peer_ids().size() == 1):
            return false
        var id: int = lan.active_peer_ids()[0]
        var admitted: String = FileAccess.get_file_as_string(folder.path_join("destination.profile"))
        if not _check(not admitted.is_empty() and lan.peer_profile_key(id) == admitted
            and lan._invite_bindings == bindings and _fingerprint(saves.world_path(game.world_id)) == before,
            "real authenticated offer admits pre-bound separate identity with unchanged invite bindings and no write"):
            return false
        _mark("destination.admitted")
        if not await _wait(func(): return _has("guest_finished") and lan.active_peer_ids().is_empty() and lan._pending.is_empty()):
            return false
        if not _check(not before.is_empty() and _fingerprint(saves.world_path(game.world_id)) == before
            and lan._player_profiles == profiles and lan._invite_bindings == bindings,
            "staged departure and denied retries leave no new roster or save, with both pre-existing invite states unchanged"):
            return false
    _submit(game, "/stop")
    return await _wait(_menu)


func _guest(other_port: int) -> bool:
    if not await _wait(func(): return _has("source.invite") and _has("destination.ready")):
        return false
    var file := "user://lan_identity.key"
    var profile_backup := file + ".qa-destination"
    var alternate_identity := Crypto.new().generate_random_bytes(32).hex_encode()
    var destination_invite := FileAccess.get_file_as_string(folder.path_join("destination.invite"))
    if not Storage.atomic_write_bytes(file, alternate_identity.to_ascii_buffer()) or not _mark("destination.profile", alternate_identity.sha256_text()):
        return false
    if manager.join_lan(ADDRESS, other_port, destination_invite) != OK or not await _wait(_world):
        return false
    _mark("boot.entered")
    if not await _wait(func(): return _has("boot.ack")):
        return false
    current_scene._leave_to_menu()
    if not await _wait(_menu) or DirAccess.rename_absolute(file, profile_backup) != OK:
        return false
    _mark("boot.ended")
    if not await _wait(func(): return _has("destination.staged.ready")):
        return false
    var invite := FileAccess.get_file_as_string(folder.path_join("source.invite"))
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world):
        return false
    _mark("guest_joined")
    var game := current_scene
    var root_transport: int = root.multiplayer.multiplayer_peer.get_instance_id()
    var guest_id := root.multiplayer.get_unique_id()
    var offline_file := file + ".qa-offline"
    var identity_digest := FileAccess.get_sha256(file)
    if not _check(not identity_digest.is_empty() and DirAccess.rename_absolute(file, offline_file) == OK,
        "source identity safely moved within disposable profile after establishing source session"):
        return false
    var source_failures: Array[String] = []
    lan.session_failed.connect(func(message: String): source_failures.append(message))
    var service := Admission.new()
    root.add_child(service)
    var offered: Array[int] = []
    var previews: Array[int] = []
    service.preview_ready.connect(func(seed: int): previews.append(seed))
    var rejected: Array[String] = []
    service.offer_received.connect(func(seed: int): offered.append(seed))
    service.failed.connect(func(reason: String): rejected.append(reason))
    var unbound_invite := FileAccess.get_file_as_string(folder.path_join("destination.unbound"))
    if not _check(service.begin_after_consent(ADDRESS, other_port, unbound_invite, alternate_identity) == OK
        and await _wait(func(): return not offered.is_empty() or not rejected.is_empty())
        and offered.is_empty() and not rejected.is_empty(), "staged handshake does not consume an unbound invite"):
        return false
    service.cancel()
    rejected.clear()
    if not _check(service.begin_after_consent(ADDRESS, other_port, destination_invite, alternate_identity) == OK
        and service.commit_ready_destination() == ERR_UNAUTHORIZED
        and await _wait(func(): return not previews.is_empty() or not rejected.is_empty())
        and previews == [SEED + 11] and offered.is_empty() and rejected.is_empty(),
        "authenticates actual destination and receives only preview before confirmation"):
        return false
    _mark("guest_preview")
    if not await _wait(func(): return _has("destination.preview.ack")):
        return false
    service.cancel()
    _mark("guest_preview_cancel")
    if not await _wait(func(): return _has("destination.cancel.ack")):
        return false
    previews.clear()
    if not _check(service.begin_after_consent(ADDRESS, other_port, destination_invite, alternate_identity) == OK
        and await _wait(func(): return not previews.is_empty() or not rejected.is_empty())
        and offered.is_empty() and rejected.is_empty() and service.commit_ready_destination() == OK
        and service.commit_ready_destination() == ERR_UNAUTHORIZED
        and await _wait(func(): return offered == [SEED + 11]),
        "only an explicit single commit yields the real destination offer"):
        return false
    _mark("guest_offered")
    if not await _wait(func(): return _has("destination.admitted")):
        return false
    service.cancel()
    await create_timer(0.65).timeout
    var not_bound := Crypto.new().generate_random_bytes(32).hex_encode()
    if not _check(service.begin_after_consent(ADDRESS, other_port, destination_invite, not_bound) == OK
        and await _wait(func(): return not rejected.is_empty()) and offered == [SEED + 11],
        "stock destination refuses new identity using already bound invite"):
        return false
    service.cancel()
    if not _check(current_scene == game and root.multiplayer.multiplayer_peer.get_instance_id() == root_transport
        and root.multiplayer.get_unique_id() == guest_id and source_failures.is_empty(),
        "source transport, game, local guest ID and callbacks untouched through offer, denial and cancel"):
        return false
    if not _check(not FileAccess.file_exists(file) and FileAccess.get_sha256(offline_file) == identity_digest
        and DirAccess.rename_absolute(offline_file, file) == OK and FileAccess.get_sha256(file) == identity_digest,
        "destination admission never requires or recreates source identity file"):
        return false
    _mark("guest_finished")
    return await _wait(_menu)


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 4 or args[0] not in ["source", "guest", "destination"] or not profile.begins_with("/tmp/cuboterra-lan-admission.") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    folder = args[2].simplify_path()
    port = int(args[1])
    if not folder.begins_with("/tmp/cuboterra-lan-admission.") or not profile.begins_with(folder + "/") or port < 1024 or port > 65535:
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
        print("FAIL LAN_ADMISSION ", args[0])
        _mark("failed")
    print("LAN_ADMISSION ", args[0], " checks=", count)
    quit(int(not ok))
