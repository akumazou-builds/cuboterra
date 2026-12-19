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


const AB := "[b]olá 界[/b]  /stop"
const BH := "B→host only"
const HA := "host→A only"
const RAPID := "unexpected rapid packet"


func _contains(game: Node, value: String) -> bool:
    for line: String in game.chat._entries:
        if value in line:
            return true
    return false


func _id(name: String) -> int:
    return int(FileAccess.get_file_as_string(folder.path_join(name + ".id")))


func _invite(name: String) -> String:
    return FileAccess.get_file_as_string(folder.path_join(name + ".invite"))


func _host(mixed: bool) -> bool:
    if not _check(manager.host_lan_persistent(SEED, port, ADDRESS, 3) == OK, "host starts owned TLS loopback"):
        return false
    _mark("a.invite", lan.lan_invite())
    _mark("b.invite", lan.lan_invite())
    if not await _wait(_world) or not await _wait(func(): return _has("a.id") and _has("b.id") and lan.active_peer_ids().size() == 2):
        return false
    var game := current_scene
    var id_a := _id("a")
    var id_b := _id("b")
    if not _check(lan._message_connection(id_a) and lan._message_connection(id_b) != mixed,
        "per-link TLS WebSocket chat negotiation; legacy link is not eligible"):
        return false
    if not _check(_complete(game, "/setid") == "/setidletimeout ", "host Tab discovers a permitted admin command"):
        return false
    var journal: String = saves.world_path(game.world_id).path_join("lan_edits.bin")
    var before := FileAccess.get_sha256(journal)
    if before.is_empty():
        return false
    if not _check(lan._route_message(lan.HOST_ID, id_a, lan._message_epoch(id_a) + 1, "stale") == ERR_DOES_NOT_EXIST,
        "a target whose membership epoch changed cannot receive a queued route"):
        return false
    _mark("ready")
    if not await _wait(func(): return _has("a.sent") and _has("b.checked")):
        return false
    if not mixed and not _check(await _wait(func(): return _contains(game, BH)), "host sees only message sent to host"):
        return false
    if not _check(not _contains(game, AB) and not _contains(game, RAPID), "relay-only message never appears in host transcript"):
        return false
    _submit(game, "/msg %d %s" % [id_a, HA])
    _check(await _wait(func(): return _has("a.received") and _has("b.isolated")),
        "host-to-A arrived; B remained isolated")
    if not _check(FileAccess.get_sha256(journal) == before, "chat did not alter the persistent LAN journal"):
        return false
    if not mixed:
        _submit(game, "/kick %d" % id_b)
        if not _check(await _wait(func(): return _has("a.stale") and _has("b.closed")), "kick removes routing for the stale connection ID"):
            return false
    _submit(game, "/stop")
    return await _wait(_menu)


func _guest(who: String, mixed: bool) -> bool:
    if not await _wait(func(): return _has(who + ".invite")):
        return false
    if manager.join_lan(ADDRESS, port, _invite(who)) != OK or not await _wait(_world):
        return false
    var game := current_scene
    _mark(who + ".id", str(lan.get_multiplayer().get_unique_id()))
    if not await _wait(func(): return _has("ready")):
        return false
    if mixed and who == "b":
        _press("command_chat")
        if not _check(not game.chat.visible and not _contains(game, AB), "legacy guest stays on old protocol with no message chat"):
            return false
        _mark("b.checked")
        if not await _wait(func(): return _has("a.received")):
            return false
        _mark("b.isolated")
        return await _wait(_menu)
    if not _check(_complete(game, "/minecraft:tel") == "/minecraft:tell "
            and _complete(game, "/setid") == "/setid", "guest Tab suggests namespaced messaging but not moderation"):
        return false
    _press("command_chat")
    var guest_list := _submit(game, "/list")
    var controls := _submit(game, "/stop")
    _submit(game, "/kick 1")
    _submit(game, "/give @s apple 1")
    if not _check(lan.local_messages_allowed() and "host" in guest_list
        and not game.lan_admin_allowed() and not "/stop" in controls and manager.lan_active()
        and game.inventory.count_of(Ids.APPLE) == 0, "guest gets only help/list/msg, never moderation/world access"):
        return false
    if who == "a":
        var id_b := _id("b")
        var queued := _submit(game, "/tell %d %s" % [id_b, AB])
        var rapid := _submit(game, "/msg %d %s" % [id_b, RAPID])
        if not _check(queued == TranslationServer.translate("Mensagem privada encaminhada para envio.")
            and rapid == TranslationServer.translate("Aguarde um momento antes de enviar outra mensagem privada."),
            "tell alias queues one literal; rapid second send is blocked"):
            return false
        _mark("a.sent")
        if mixed and not _check(await _wait(func(): return _contains(game, String(TranslationServer.translate(
                "Mensagem privada não encaminhada. Confira /list ou tente novamente.")))),
            "sending to a legacy peer fails without delivering or downgrading"):
            return false
        if not _check(await _wait(func(): return _contains(game, HA)) and not _contains(game, BH),
            "A receives only host-to-A and not B-to-host"):
            return false
        _mark("a.received")
        if not mixed:
            if not await _wait(func(): return not lan.message_peer_ids().has(id_b)):
                return false
            var stale := _submit(game, "/msg %d stale" % id_b)
            if not _check(stale == TranslationServer.translate("Destinatário indisponível para mensagens privadas. Confira /list."),
                "departed target is not addressable"):
                return false
            _mark("a.stale")
        return await _wait(_menu)

    if not _check(await _wait(func(): return _contains(game, AB)) and not game.chat._log.bbcode_enabled
        and AB in game.chat._log.get_parsed_text(), "B receives exact UTF-8 and BBCode/command-looking text literally"):
        return false
    _submit(game, "/w host " + BH)
    _mark("b.checked")
    if not await _wait(func(): return _has("a.received")):
        return false
    if not _check(not _contains(game, HA) and not _contains(game, RAPID), "B sees neither host-to-A nor blocked rapid message"):
        return false
    _mark("b.isolated")
    if not await _wait(_menu):
        return false
    _mark("b.closed")
    return true


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 4 or args[0] not in ["host", "a", "b"] or not profile.begins_with("/tmp/") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    folder = args[2].simplify_path()
    port = int(args[1])
    if not folder.begins_with("/tmp/cuboterra-lan-message.") or not profile.begins_with(folder + "/") or port < 1024 or port > 65535:
        quit(2)
        return
    manager = root.get_node("Game")
    lan = root.get_node("Lan")
    saves = root.get_node("SaveManager")
    var mixed := args[3] == "mixed"
    if args[0] == "host":
        var codec = load("res://scripts/network/lan_message_codec.gd")
        if not _check(not codec.valid_text("x\ty") and not codec.valid_text("z" + String.chr(0x202e))
            and not codec.valid_utf8(PackedByteArray([0xc0, 0xaf]))
            and not codec.valid_utf8(PackedByteArray([0x61, 0x00, 0x62])) and not codec.valid_text("界".repeat(130))
            and codec.valid_text("界".repeat(128)), "controls, malformed UTF-8 and byte limits rejected"):
            quit(1)
            return
    var ok := await _host(mixed) if args[0] == "host" else await _guest(args[0], mixed)
    if not ok:
        print("FAIL LAN_MESSAGE ", args[0])
        _mark("failed")
    print("LAN_MESSAGE ", args[0], " checks=", count)
    quit(int(not ok))
