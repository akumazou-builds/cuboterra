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
    if manager.host_lan_persistent(SEED, port, ADDRESS, 3) != OK or not _mark("invite", lan.lan_invite()) or not await _wait(_world):
        return false
    var game := current_scene
    var world_id: String = game.world_id
    if not await _wait(func(): return _has("guest_ready") and lan.active_peer_ids().size() == 1):
        return false
    var id: int = lan.active_peer_ids()[0]
    var key: String = lan.peer_profile_key(id)
    var file: String = saves.world_path(world_id).path_join(Moderation.FILE)
    if not _check("/whitelist" in _submit(game, "/help") and lan.whitelist_status() == {"enabled": false, "receipts": PackedStringArray()},
        "allowlist is installed only for persistent invite host and defaults disabled"):
        return false
    if DirAccess.make_dir_absolute(file + ".tmp") != OK:
        return false
    _submit(game, "/whitelist on")
    if DirAccess.remove_absolute(file + ".tmp") != OK:
        return false
    if not _check(not lan.whitelist_status()["enabled"] and not FileAccess.file_exists(file),
        "failed disk write cannot enable allowlist in memory"):
        return false
    var receipt := "allow-000001"
    var added := _submit(game, "/whitelist add " + str(id))
    var again := _submit(game, "/whitelist add " + str(id))
    var listed := _submit(game, "/whitelist list")
    var entries: PackedStringArray = lan.whitelist_status()["receipts"]
    if not _check(receipt in added and receipt in again and receipt in listed and key not in listed and ADDRESS not in listed
        and entries.size() == 1 and entries[0] == receipt, "host command lists only a stable opaque receipt"):
        return false
    _submit(game, "/whitelist on")
    var stored: Variant = saves.load_lan_moderation(world_id)
    if not _check(stored is Dictionary and stored["allow"]["enabled"] and stored["allow"]["entries"].size() == 1,
        "allow state is persisted before activation"):
        return false
    game._leave_to_menu()
    if not await _wait(_menu) or manager.host_lan_persistent(SEED, port, ADDRESS, 3, world_id) != OK \
            or not _mark("reopen_invite", lan.lan_invite()) or not await _wait(_world):
        return false
    game = current_scene
    if not _check(await _wait(func(): return _has("allow_joined") and lan.active_peer_ids().size() == 1)
        and lan.peer_profile_key(lan.active_peer_ids()[0]) == key and receipt in _submit(game, "/whitelist list"),
        "same stable authenticated profile is admitted on reopening"):
        return false
    _submit(game, "/whitelist remove " + receipt)
    id = lan.active_peer_ids()[0]
    if game.kick_lan_guest(id) != OK or not _mark("removed"):
        return false
    if not _check(await _wait(func(): return _has("rejected")) and lan.active_peer_ids().is_empty(),
        "removed profile with otherwise valid invite is rejected before admission"):
        return false
    _submit(game, "/whitelist off")
    if not _mark("disabled") or not await _wait(func(): return _has("guest_rejoined") and lan.active_peer_ids().size() == 1):
        return false
    var passed := _check(not lan.whitelist_status()["enabled"] and lan.whitelist_status()["receipts"].is_empty(),
        "disabling permits existing invite again without recreating entry")
    game._leave_to_menu()
    return await _wait(_menu) and passed


func _guest() -> bool:
    if not await _wait(func(): return _has("invite")):
        return false
    var invite := FileAccess.get_file_as_string(folder.path_join("invite"))
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world):
        return false
    var game := current_scene
    if not _check("/whitelist" not in _submit(game, "/help") and game.change_lan_whitelist("off", "").get("error") == ERR_UNAUTHORIZED,
        "guests cannot discover or change host allowlist"):
        return false
    if not _mark("guest_ready") or not await _wait(_menu) or not await _wait(func(): return _has("reopen_invite")):
        return false
    invite = FileAccess.get_file_as_string(folder.path_join("reopen_invite"))
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world) or not _mark("allow_joined") or not await _wait(_menu):
        return false
    if not await _wait(func(): return _has("removed")) or manager.join_lan(ADDRESS, port, invite) != OK:
        return false
    if not _check(await _wait(func(): return manager.lan_menu_notice == TranslationServer.translate("Este perfil não está na lista de permissão deste mundo LAN.")) and not manager.lan_active(),
        "allowlist refusal reaches guest without entering world"):
        return false
    if not _mark("rejected") or not await _wait(func(): return _has("disabled")):
        return false
    if manager.join_lan(ADDRESS, port, invite) != OK or not await _wait(_world) or not _mark("guest_rejoined"):
        return false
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
        print("FAIL LAN_WHITELIST ", args[0])
        _mark("failed")
    print("LAN_WHITELIST ", args[0], " checks=", count)
    quit(int(not ok))
