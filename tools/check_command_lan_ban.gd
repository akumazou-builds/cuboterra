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


func _host() -> bool:
    if not _check(manager.host_lan_persistent(SEED, port, ADDRESS, 3) == OK, "host opens native invite-based LAN session"):
        return false
    var invite: String = lan.lan_invite()
    if not _mark("invite", invite) or not await _wait(_world):
        return false
    var game := current_scene
    var world_id: String = game.world_id
    if not await _wait(func(): return _has("guest_ready") and lan.active_peer_ids().size() == 1):
        return false
    var id: int = lan.active_peer_ids()[0]
    if not await _wait(func(): return lan.peer_position(id).is_finite()):
        return false
    var key: String = lan.peer_profile_key(id)
    var initial_file: String = saves.world_path(world_id).path_join(Moderation.FILE)
    var help := _submit(game, "/help")
    if not _check("/ban <guest-id>" in help and "/pardon <ban-id>" in help, "host allowlist shows moderation commands"):
        return false
    _submit(game, "/ban 1")
    _submit(game, "/ban -1")
    _submit(game, "/pardon ban-000999")
    if not _check(lan.active_peer_ids().has(id) and lan.ban_receipts().is_empty(), "invalid receipts/IDs do not mutate the host session"):
        return false
    var block := initial_file + ".tmp"
    if DirAccess.make_dir_absolute(block) != OK:
        return false
    var denied := _submit(game, "/ban " + str(id))
    if DirAccess.remove_absolute(block) != OK:
        return false
    if not _check(lan.active_peer_ids().has(id) and lan.ban_receipts().is_empty() and not FileAccess.file_exists(initial_file)
        and denied == TranslationServer.translate("Não foi possível salvar o banimento; a conexão foi mantida."),
        "failed persistence keeps the guest connected and does not publish a ban"):
        return false
    var feet: Vector3 = lan.peer_position(id)
    var banned := _submit(game, "/ban " + str(id))
    var list := _submit(game, "/banlist")
    var receipt := "ban-000001"
    var state: Variant = saves.load_lan_state(world_id)
    if not _check(receipt in banned and receipt in list and key not in list and ADDRESS not in list and invite not in list
        and lan.active_peer_ids().is_empty() and state is Dictionary and state.players.has(key),
        "ban persists before disconnect; only receipt displayed, aligned native player state retained"):
        return false
    var saved: Array = state.players[key].pos
    if not _check(saved.size() == 3 and feet.distance_to(Vector3(saved[0], saved[1], saved[2])) < 0.04,
        "ban leaves the guest's native position checkpoint intact"):
        return false
    if not _mark("banned", JSON.stringify(saved)) or not await _wait(func(): return _has("rejected1")):
        return false
    game._leave_to_menu()
    if not await _wait(_menu) or manager.host_lan_persistent(SEED, port, ADDRESS, 3) != OK or not _mark("other_invite", lan.lan_invite()) or not await _wait(_world):
        return false
    if not _check(await _wait(func(): return _has("other_joined") and lan.active_peer_ids().size() == 1),
        "same profile can enter another host world"):
        return false
    current_scene._leave_to_menu()
    if not await _wait(_menu) or manager.host_lan_persistent(SEED, port, ADDRESS, 3, world_id) != OK or not _mark("reopen_invite", lan.lan_invite()) or not await _wait(_world):
        return false
    game = current_scene
    if not _check(receipt in _submit(game, "/banlist") and await _wait(func(): return _has("rejected2")),
        "ban persists across reopening and a newly issued valid invite"):
        return false
    if DirAccess.make_dir_absolute(block) != OK:
        return false
    var fail_pardon := _submit(game, "/pardon " + receipt)
    if DirAccess.remove_absolute(block) != OK:
        return false
    if not _check(receipt in lan.ban_receipts() and fail_pardon == TranslationServer.translate("Não foi possível salvar o perdão; o banimento foi mantido."),
        "failed pardon leaves the ban enforceable"):
        return false
    _submit(game, "/pardon " + receipt)
    var stored: Variant = saves.load_lan_moderation(world_id)
    if not _check(lan.ban_receipts().is_empty() and stored is Dictionary and stored["records"].is_empty() and stored["next"] == 2,
        "pardon persists without recycling the moderation receipt"):
        return false
    if not _mark("pardoned") or not await _wait(func(): return _has("guest_rejoined") and lan.active_peer_ids().size() == 1):
        return false
    _check(lan.peer_profile_key(lan.active_peer_ids()[0]) == key, "pardoned profile is admitted again")
    game._leave_to_menu()
    if not await _wait(_menu):
        return false
    var correct := FileAccess.get_file_as_bytes(initial_file)
    if correct.is_empty() or not Storage.atomic_write_bytes(initial_file, "{invalid".to_utf8_buffer()):
        return false
    var corrupt_reopen: Error = manager.host_lan_persistent(SEED, port, ADDRESS, 3, world_id)
    var repaired := Storage.atomic_write_bytes(initial_file, correct)
    return _check(repaired and corrupt_reopen == ERR_FILE_CORRUPT and not manager.lan_active(),
        "invalid moderation metadata refuses hosting instead of silently reopening admission")


func _await_rejection(marker: String, invite: String) -> bool:
    if manager.join_lan(ADDRESS, port, invite) != OK:
        return false
    if not await _wait(func(): return manager.lan_menu_notice == TranslationServer.translate("Este perfil está banido deste mundo LAN.")):
        return false
    return _check(not manager.lan_active() and _menu(), "authenticated reconnect refused before world admission") and _mark(marker)


func _guest() -> bool:
    if not await _wait(func(): return _has("invite")):
        return false
    var invite := FileAccess.get_file_as_string(folder.path_join("invite"))
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world):
        return false
    var game := current_scene
    _press("command_chat")
    var denial: String = game.chat._command("banlist")
    if not _check(not game.chat.visible and game.ban_lan_guest(1).get("error") == ERR_UNAUTHORIZED
        and game.pardon_lan_guest("ban-000001") == ERR_UNAUTHORIZED
        and denial == TranslationServer.translate("Comandos de mundo só funcionam no modo solo."),
        "guest has no LAN ban or pardon privileges"):
        return false
    game.player.rotation.y = .7
    if not _mark("guest_ready") or not await _wait(_menu) or not await _wait(func(): return _has("banned")):
        return false
    if not await _await_rejection("rejected1", invite) or not await _wait(func(): return _has("other_invite")):
        return false
    invite = FileAccess.get_file_as_string(folder.path_join("other_invite"))
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world) or not _mark("other_joined") or not await _wait(_menu):
        return false
    if not await _wait(func(): return _has("reopen_invite")):
        return false
    invite = FileAccess.get_file_as_string(folder.path_join("reopen_invite"))
    if not await _await_rejection("rejected2", invite) or not await _wait(func(): return _has("pardoned")):
        return false
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world):
        return false
    var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("banned")))
    if not _check(saved is Array and saved.size() == 3 and current_scene.player.position.distance_to(Vector3(saved[0], saved[1], saved[2])) < .45,
        "pardon restores admission and preserves the guest position"):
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
        print("FAIL LAN_BAN ", args[0])
        _mark("failed")
    print("LAN_BAN ", args[0], " checks=", count)
    quit(int(not ok))
