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


func _near_ground(voxel: Node, host: Vector3, guest: Vector3) -> Vector3i:
    var center := Vector3i(guest.floor())
    var eye := guest + Vector3.UP * 1.62
    for dz in range(-3, 4):
        for dx in range(-3, 4):
            for y in range(center.y - 2, center.y + 3):
                var p := Vector3i(center.x + dx, y, center.z + dz)
                var point := Vector3(p) + Vector3(.5, -.03, .5)
                if eye.distance_to(point) > 3.8 or Vector2(point.x - guest.x, point.z - guest.z).length() < 1.3 or Vector2(point.x - host.x, point.z - host.z).length() < 1.3:
                    continue
                if voxel.get_block(p.x, p.y, p.z) != Ids.AIR or not voxel.is_solid(p.x, p.y - 1, p.z):
                    continue
                var hit: Dictionary = voxel.raycast(eye, point - eye, 4.5)
                if not hit.is_empty() and hit.pos == p + Vector3i.DOWN and hit.normal == Vector3i.UP:
                    return p
    return Vector3i(0, -1, 0)


func _expire(policy: Node, id: int) -> void:
    # Backdate the last accepted activity in a disposable fixture, but leave
    # scheduling/checkpoint/disconnection to the real one-shot timer.
    policy._entries[id]["last"] = Time.get_ticks_usec() - policy.timeout_usec - 10
    policy._rearm()


func _host() -> bool:
    if not _check(manager.host_lan_persistent(SEED, port, ADDRESS, 3) == OK, "owned TLS loopback host opens"):
        return false
    if not _mark("invite", lan.lan_invite()) or not await _wait(_world):
        return false
    var game := current_scene
    var world_id: String = game.world_id
    if not await _wait(func(): return _has("guest_ready") and lan.active_peer_ids().size() == 1):
        return false
    var id: int = lan.active_peer_ids()[0]
    if not await _wait(func(): return lan.peer_position(id).is_finite()):
        return false
    if not _check(lan._idle_policy == null and "/setidletimeout" in _submit(game, "/help"), "disabled by default; only host help exposes command"):
        return false
    _submit(game, "/setidletimeout -1")
    _submit(game, "/setidletimeout 121")
    if not _check(lan._idle_policy == null, "invalid minutes do not create a timer"):
        return false
    _submit(game, "/setidletimeout 1")
    var policy: Node = lan._idle_policy
    if not _check(policy != null and policy.timeout_usec == 60_000_000 and not policy._timer.is_stopped()
        and policy._entries.has(id) and not policy._entries.has(lan.HOST_ID), "opt-in arms one real timer only for admitted guests"):
        return false
    var last: int = policy._entries[id]["last"]
    var packet: int = lan._last_receive_us[id]
    await create_timer(.5).timeout
    if not _check(lan._last_receive_us[id] > packet and policy._entries[id]["last"] == last, "identical accepted heartbeat does not reset idle deadline"):
        return false
    _mark("look")
    if not _check(await _wait(func(): return _has("looked") and policy._entries[id]["last"] > last),
        "server-accepted real yaw change resets the deadline"):
        return false
    last = policy._entries[id]["last"]
    var at: Vector3 = lan.peer_position(id)
    _mark("move")
    if not _check(await _wait(func(): return _has("moved") and lan.peer_position(id).distance_to(at) >= .2 and policy._entries[id]["last"] > last),
        "server-accepted real change of position resets the deadline"):
        return false
    last = policy._entries[id]["last"]
    var tile := _near_ground(game.world, game.player.global_position, lan.peer_position(id))
    if tile.y < 0 or not _mark("edit_cell", JSON.stringify([tile.x, tile.y, tile.z])):
        return false
    if not _check(await _wait(func(): return game.world.get_block(tile.x, tile.y, tile.z) == Ids.PLANKS and policy._entries[id]["last"] > last), "approved and saved guest terrain action resets the deadline"):
        return false
    var journal: String = saves.world_path(world_id).path_join("lan_edits.bin")
    var hold := journal + ".qa_idle_hold"
    if DirAccess.rename_absolute(journal, hold) != OK:
        return false
    _expire(policy, id)
    var suspended := await _wait(func(): return policy._entries.has(id) and policy._entries[id]["suspended"])
    var restored := DirAccess.rename_absolute(hold, journal) == OK
    await create_timer(.45).timeout
    if not _check(suspended and restored and lan.active_peer_ids().has(id) and policy._timer.is_stopped(),
        "failed checkpoint preserves connection and suspends retries"):
        return false
    _mark("look_again")
    if not _check(await _wait(func(): return not policy._entries[id]["suspended"] and not policy._timer.is_stopped()),
        "substantive activity rearms a suspended guest without polling"):
        return false
    _submit(game, "/setidletimeout 0")
    if not _check(lan._idle_policy == null and policy._timer.is_stopped() and lan.active_peer_ids().has(id),
        "zero stops the single timer and clears tracking without touching the connection"):
        return false
    _submit(game, "/setidletimeout 1")
    policy = lan._idle_policy
    var key: String = lan.peer_profile_key(id)
    _expire(policy, id)
    if not _check(await _wait(func(): return lan.active_peer_ids().is_empty() and _has("idle_exit")),
        "real timer automatically removes only the inactive guest"):
        return false
    var stored: Variant = saves.load_lan_state(world_id)
    if not _check(manager.lan_active() and stored is Dictionary and stored.players.has(key),
        "host stays online and native guest state is saved"):
        return false
    game._leave_to_menu()
    if not await _wait(_menu) or manager.host_lan_persistent(SEED, port, ADDRESS, 3, world_id) != OK or not await _wait(_world):
        return false
    if not _check(lan._idle_policy == null, "rehosting a saved world does not persist the timeout"):
        return false
    current_scene._leave_to_menu()
    return await _wait(_menu)


func _guest() -> bool:
    if not await _wait(func(): return _has("invite")):
        return false
    var invite := FileAccess.get_file_as_string(folder.path_join("invite"))
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world):
        return false
    var game := current_scene
    var actor: Node3D = game.player
    actor.flying = true
    actor.velocity = Vector3.ZERO
    if not _check(not game.set_lan_idle_timeout(1) and not game.lan_admin_allowed(), "guest cannot configure idle policy"):
        return false
    if not _mark("guest_ready") or not await _wait(func(): return _has("look")):
        return false
    actor.rotation.y += .5
    if not _mark("looked") or not await _wait(func(): return _has("move")):
        return false
    actor.teleport(actor.global_position + Vector3.UP * .25)
    if not _mark("moved") or not await _wait(func(): return _has("edit_cell")):
        return false
    var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("edit_cell")))
    if not raw is Array or raw.size() != 3:
        return false
    var tile := Vector3i(int(raw[0]), int(raw[1]), int(raw[2]))
    if not game.request_lan_build(tile, Ids.PLANKS) or not await _wait(func(): return _has("look_again")):
        return false
    actor.rotation.y += .5
    if not _check(await _wait(_menu), "idle kick returns guest to menu"):
        return false
    return _mark("idle_exit")


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 3 or args[0] not in ["host", "guest"] or not profile.begins_with("/tmp/") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    folder = args[2].simplify_path()
    port = int(args[1])
    if not folder.begins_with("/tmp/") or port < 1024 or port > 65535:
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
    var ok := await _host() if args[0] == "host" else await _guest()
    ok = _check(FileAccess.get_sha256(path) == checksum, "isolated solo witness unchanged") and ok
    if not ok:
        print("FAIL LAN_IDLE ", args[0])
        _mark("failed")
    print("LAN_IDLE ", args[0], " checks=", count)
    quit(int(not ok))
