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


func _host() -> bool:
    if not _check(manager.host_lan_persistent(SEED, port, ADDRESS, 3) == OK, "host opens persistent TLS loopback"):
        return false
    var invite: String = lan.lan_invite()
    if invite.is_empty() or not _mark("invite", invite) or not await _wait(_world):
        return false
    var game := current_scene
    if not await _wait(func(): return _has("guest_ready") and lan.active_peer_ids().size() == 1):
        return false
    var id: int = lan.active_peer_ids()[0]
    if not await _wait(func(): return lan.peer_position(id).is_finite()):
        return false
    var key: String = lan.peer_profile_key(id)
    var slash := InputEventKey.new()
    slash.keycode = KEY_SLASH
    slash.physical_keycode = KEY_SLASH
    slash.pressed = true
    root.push_input(slash)
    if not _check(game.chat.visible and game.chat.input.text == "/", "local slash opens admin chat with slash inserted"):
        return false
    var help := _submit(game, "/help")
    var reply := _submit(game, "/list")
    if not _check("/kick <guest-id> · /stop" in help and "/ban <guest-id>" in help and str(id) in reply and not key.is_empty()
            and key not in reply and ADDRESS not in reply and invite not in reply, "host chat allowlist and ephemeral ID only"):
        return false
    var stock: int = game.lan_stock()
    _submit(game, "/give @s apple 1")
    _submit(game, "/execute if entity @s run kick " + str(id))
    _submit(game, "/kick 1")
    _submit(game, "/kick -1")
    _submit(game, "/kick 2147483648")
    if not _check(lan.active_peer_ids().has(id) and game.lan_stock() == stock and manager.lan_active(), "host self/invalid IDs and generic commands cannot disconnect or change inventory"):
        return false

    var journal: String = saves.world_path(game.world_id).path_join("lan_edits.bin")
    var moved := journal + ".qa_hold"
    if DirAccess.rename_absolute(journal, moved) != OK:
        return false
    var rejected := _submit(game, "/kick " + str(id))
    var restored := DirAccess.rename_absolute(moved, journal) == OK
    if not _check(restored and lan.active_peer_ids().has(id) and rejected == TranslationServer.translate(
        "A posição do visitante não pôde ser salva; a conexão foi mantida."), "failed persistence refuses kick and preserves the guest connection"):
        return false

    var feet: Vector3 = lan._peer_positions[id]
    var kicked := _submit(game, "/kick " + str(id))
    var state: Variant = saves.load_lan_state(game.world_id)
    if not _check(kicked == String(TranslationServer.translate("Visitante %d desconectado da LAN.")) % id
        and state is Dictionary and state.players.has(key) and lan.active_peer_ids().is_empty()
        and manager.lan_active() and not game._lan_avatar_positions.has(id) and lan.peer_profile_key(id).is_empty(),
        "host kick removes roster and private in-memory membership only after native persistence"):
        return false
    var saved: Array = state.players[key].pos
    if not _check(feet.distance_to(Vector3(saved[0], saved[1], saved[2])) < 0.01, "host durable state has last accepted guest pose"):
        return false
    _mark("kicked", JSON.stringify(saved))
    if not _check(await _wait(func(): return _has("guest_rejoined") and lan.active_peer_ids().size() == 1), "same guest rejoins; kick is not a ban"):
        return false
    game._leave_to_menu()
    return await _wait(_menu)


func _guest() -> bool:
    if not await _wait(func(): return _has("invite")):
        return false
    var invite := FileAccess.get_file_as_string(folder.path_join("invite"))
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world):
        return false
    var game := current_scene
    _press("command_chat")
    var guest_reply: String = game.chat._command("list")
    var direct: Error = game.kick_lan_guest(1)
    if not _check(not game.chat.visible and not game.lan_admin_allowed() and direct == ERR_UNAUTHORIZED
        and guest_reply == TranslationServer.translate("Comandos de mundo só funcionam no modo solo.")
        and game.chat._command("kick 1") == guest_reply, "guest has no admin chat, list or kick entry point"):
        return false
    var actor: Node3D = game.player
    actor.rotation.y = 0.7
    if not _mark("guest_ready") or not await _wait(_menu) or not await _wait(func(): return _has("kicked")):
        return false
    if not _check(not manager.lan_active() and not DirAccess.dir_exists_absolute("user://lan_sandboxes"), "guest returns to menu and does not create host saves"):
        return false
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world):
        return false
    actor = current_scene.player
    var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("kicked")))
    if not _check(saved is Array and saved.size() == 3 and actor.position.distance_to(Vector3(saved[0], saved[1], saved[2])) < 0.45,
        "same guest restores persisted position on rejoin"):
        return false
    _mark("guest_rejoined")
    return await _wait(_menu)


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
        print("FAIL LAN_KICK ", args[0])
        _mark("failed")
    print("LAN_KICK ", args[0], " checks=", count)
    quit(int(not ok))
