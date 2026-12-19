extends SceneTree

const SEED := 1557406479
const ADDRESS := "127.0.0.1"
var port := 0
var manager: Node
var saves: Node
var lan: Node
var count := 0


func _initialize() -> void:
    _run.call_deferred()


func _wait(probe: Callable) -> bool:
    var until := Time.get_ticks_msec() + 25000
    while Time.get_ticks_msec() < until:
        if probe.call():
            return true
        await process_frame
    return false


func _check(ok: bool, label: String) -> bool:
    count += int(ok)
    print("PASS " if ok else "FAIL ", label)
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


const TEAM_TEXT := "[b]Ação 界[/b]  /stop"
const NO_TEAM_TEXT := "No membership: must never echo"
const BLOCKED_TEXT := "Denied BiDi"
const TEAM_UPDATED := "Equipes da sessão LAN atualizadas."
const REFUSED := "Mensagem de equipe indisponível. Confira sua equipe ou tente novamente."


func _count_lines(game: Node, value: String) -> int:
    if not is_instance_valid(game):
        return 0
    var found := 0
    for line: String in game.chat._entries:
        found += int(value in line)
    return found


func _run() -> void:
    var args := OS.get_cmdline_user_args()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if args.size() != 1 or not profile.begins_with("/tmp/cuboterra-lan-team-ui.") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    port = int(args[0])
    if port < 1024 or port > 65535:
        quit(2)
        return
    manager = root.get_node("Game")
    lan = root.get_node("Lan")
    saves = root.get_node("SaveManager")
    var settings := root.get_node("Settings")
    settings.quality = 0
    settings.surface_cache_mb = 128
    var ok := await _host()
    print("LAN_TEAM_UI checks=", count)
    quit(int(not ok))


func _host() -> bool:
    if not _check(manager.host_lan_persistent(SEED, port, ADDRESS, 2) == OK and await _wait(_world), "host starts a disposable gated TLS world"):
        return false
    var game := current_scene
    var journal: String = saves.world_path(game.world_id).path_join("lan_edits.bin")
    var prior := FileAccess.get_sha256(journal)
    if not _check(_complete(game, "/minecraft:tm") == "/minecraft:tm "
            and "/teammsg" in _submit(game, "/help") and "/team <add" in game.chat._entries.back(),
            "native chat Tab and /help discover host commands"):
        return false
    if not _check(_complete(game, "/minecraft:o") == "/minecraft:op "
            and _complete(game, "/deo") == "/deop "
            and "/op <guest-id>" in _submit(game, "/help")
            and tr("Autoriza ou revoga apenas a organização de equipes nesta conexão LAN, sem acesso à moderação ou ao mundo.") in _submit(game, "/help minecraft:deop"),
            "op/deop discovery, complete usage and restricted scope are visible to host"):
        return false
    if not _check(_submit(game, "/op @s") == game.chat.LAN_TEAM_GRANT_USAGE
            and _submit(game, "/op 1") == game.chat.LAN_TEAM_GRANT_USAGE
            and _submit(game, "/op 42 extra") == game.chat.LAN_TEAM_GRANT_USAGE
            and _submit(game, "/deop 42") == tr("Não foi possível alterar o operador. Use /list e escolha um visitante compatível.")
            and not lan.local_team_operator(), "op rejects host, malformed, and nonexistent targets"):
        return false
    if not _check(_submit(game, "/team add builders") == tr(TEAM_UPDATED)
            and "builders" in _submit(game, "/team list")
            and _submit(game, "/team join builders @s") == tr(TEAM_UPDATED), "host creates, lists and joins team via @s"):
        return false
    _submit(game, "/minecraft:tm " + BLOCKED_TEXT + String.chr(0x202e))
    if not _check(_count_lines(game, BLOCKED_TEXT) == 0 and not game.chat._history.any(func(line): return BLOCKED_TEXT in line)
            and game.chat._entries.back() == tr("Use texto sem controles, até 140 caracteres e 384 bytes."),
            "BiDi denied; raw text is neither displayed nor recalled"):
        return false
    _submit(game, "/minecraft:tm " + TEAM_TEXT)
    if not _check(_count_lines(game, TEAM_TEXT) == 1 and TEAM_TEXT in game.chat._log.get_parsed_text()
            and not game.chat._log.bbcode_enabled and not game.chat._history.any(func(line): return TEAM_TEXT in line),
            "host receives a single literal trusted echo; no typed command or up-arrow history"):
        return false
    if not _check(_submit(game, "/team leave @s") == tr(TEAM_UPDATED), "host leaves team"):
        return false
    await create_timer(.85).timeout
    _submit(game, "/teammsg " + NO_TEAM_TEXT)
    if not _check(_count_lines(game, NO_TEAM_TEXT) == 0 and not game.chat._history.any(func(line): return NO_TEAM_TEXT in line)
            and game.chat._entries.back() == tr(REFUSED), "non-member sees refusal but not raw message"):
        return false
    if not _check(_submit(game, "/team remove builders") == tr(TEAM_UPDATED) and lan.team_catalog().is_empty()
            and not prior.is_empty() and FileAccess.get_sha256(journal) == prior, "remove clears roster and no persistent LAN journal changes"):
        return false
    _submit(game, "/stop")
    return _check(await _wait(_menu), "stop returns to the menu")
