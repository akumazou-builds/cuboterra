extends SceneTree
## Submit the slash command through the visible LineEdit. Input and sandbox
## are real; headless does not certify graphical readability.

const Tellraw = preload("res://scripts/systems/command_tellraw.gd")
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failed += int(not ok)


func _key(code: Key, unicode_value: int = 0) -> void:
    var event := InputEventKey.new()
    event.keycode = code
    event.physical_keycode = code
    event.unicode = unicode_value
    event.pressed = true
    Input.parse_input_event(event)
    await process_frame
    var released := event.duplicate() as InputEventKey
    released.pressed = false
    Input.parse_input_event(released)
    await process_frame


func _submit_ui(game: Node, command: String) -> bool:
    if game.chat.visible:
        game.chat.close()
    await _key(KEY_SLASH, 47)
    if not game.chat.visible or not game.chat.input.has_focus():
        return false
    game.chat.input.text = command
    await _key(KEY_ENTER)
    return not game.chat.visible


func _witness(game: Node, literal: String) -> bool:
    var labels := game.hud._msg_box.get_children() as Array
    if labels.is_empty():
        return false
    var current := labels.back() as Label
    return (current != null and current.text == literal and current.is_visible_in_tree()
        and current.auto_translate_mode == Node.AUTO_TRANSLATE_MODE_DISABLED
        and game.chat._entries.back() == literal and game.chat._log.get_parsed_text().ends_with(literal)
        and not game.chat._log.bbcode_enabled)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var id: String = saves.create_world("Tellraw command QA", 121126, 0, 0, 2)
    if not session.start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < until and not (is_instance_valid(current_scene)
            and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started")):
        await process_frame
    if not is_instance_valid(current_scene) or not current_scene.get("started"):
        quit(2)
        return
    var game := current_scene
    var original: Dictionary = game.meta.duplicate(true)
    var literal := "[b]A  árvore[/b]  "
    _check(await _submit_ui(game, '/tellraw @s {"text":"[b]A  árvore[/b]  "}') and _witness(game, literal),
        "slash + Enter submits JSON text literally into real chat and visible HUD")
    _check(await _submit_ui(game, '/minecraft:tellraw @p "\\u96ea\\n[ok]"') and _witness(game, "雪\n[ok]"),
        "namespaced command, escaped Unicode and real line break survive")
    _check(await _submit_ui(game, "/tellraw @a {text:'Jogar'}") and _witness(game, "Jogar")
        and TranslationServer.translate("Jogar") == "Play", "SNBT plain text is not auto-translated")
    var log_count: int = game.chat._entries.size()
    _check(await _submit_ui(game, '/execute if entity @s run tellraw @a "A  B\\tC"') and _witness(game, "A  B\tC")
        and game.chat._entries.size() == log_count + 2,
        "nested /execute success keeps original component spacing and emits once")
    _check(game.chat._command('execute unless entity @s run tellraw @s "No"') == TranslationServer.translate("Condição não satisfeita.")
        and not game.chat._literal_reply, "a failed predicate never emits tellraw")
    _check(game.chat._command('help tellraw').contains(Tellraw.USAGE), "tellraw is discoverable with /help")
    for bad in ['tellraw @r "No"', 'tellraw @s[tag=ready] "No"', 'tellraw @e "No"']:
        _check(game.chat._command(bad).contains("must be @s") and not game.chat._literal_reply, "rejects unsupported target: " + bad)
    for rich in ['tellraw @s ["One", "Two"]', 'tellraw @s {"text":"Bad","clickEvent":{"action":"run_command","value":"/kill"}}',
            'tellraw @s {"text":"Bad","color":"red"}', 'tellraw @s {"translate":"Jogar"}',
            'tellraw @s {"text":"X","text":"Y"}']:
        _check(game.chat._command(rich).contains("rich components") and not game.chat._literal_reply, "rich syntax not interpreted")
    for bad in ['tellraw @s ""', 'tellraw @s {"text":"  "}', 'tellraw @s "one" "two"', 'tellraw @s {"text":"x"} debris',
            'tellraw @s "bad\\q"', 'tellraw @s "\\u0000other"', 'tellraw @s "bad\\u1Z00"', 'tellraw @s "\\uD83D"', 'tellraw @s "\\uDE03"']:
        _check(game.chat._command(bad).contains("invalid or empty") and not game.chat._literal_reply, "strict bounded literal rejects malformed/control/empty")
    _check(not Tellraw.apply('tellraw @s "' + "q".repeat(181) + '"').literal, "direct parser obeys command text budget")
    _check(Tellraw.apply("tellraw @s {text:'it\\'s safe'}").text == "it's safe", "SNBT single quote escape preserved")
    _check(Tellraw.apply('tellraw @s "\\uD83D\\uDE03"').text == "😃", "JSON surrogate pair decodes one emoji")
    game._lan_mode = true
    _check(game.chat._command('tellraw @s "LAN"') == TranslationServer.translate("Comandos de mundo só funcionam no modo solo.") and not game.chat._literal_reply,
        "LAN gate blocks tellraw")
    game._lan_mode = false
    game.hunger_games = true
    game.spectator = true
    _check(game.chat._command('tellraw @s "HG"').contains("unavailable") and not game.chat._literal_reply, "Hunger Games spectator cannot use tellraw")
    game.hunger_games = false
    game.spectator = false
    game.solo_spectator = true
    _check(game.chat._command('tellraw @s "spectator"').contains("unavailable") and not game.chat._literal_reply,
        "solo spectator whitelist stays unchanged")
    game.solo_spectator = false
    _check(game.meta == original, "tellraw never mutates saved data")
    session.return_to_menu()
    await scene_changed
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("TELLRAW failures=", failed)
    quit(int(failed > 0))
