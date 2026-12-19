extends SceneTree
## Solo world, visible chat/HUD, real Enter, and save/reopen. Verify that
## team metadata changes only names/presentation, not gameplay privileges.

const Ids = preload("res://scripts/core/ids.gd")
const Team = preload("res://scripts/systems/command_team.gd")
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _open_world(id: String) -> Node:
    if not root.get_node("Game").start_world(id):
        return null
    var deadline := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < deadline:
        if (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
                and current_scene.get("started") and current_scene.get("world_id") == id):
            return current_scene
        await process_frame
    return null


func _key(code: Key, codepoint := 0) -> void:
    var press := InputEventKey.new()
    press.keycode = code
    press.physical_keycode = code
    press.unicode = codepoint
    press.pressed = true
    Input.parse_input_event(press)
    await process_frame
    var released := press.duplicate() as InputEventKey
    released.pressed = false
    Input.parse_input_event(released)
    await process_frame


func _submit(game: Node, text: String) -> bool:
    if game.chat.visible:
        game.chat.close()
    await _key(KEY_SLASH, 47)
    if not game.chat.visible or not game.chat.input.has_focus():
        return false
    game.chat.input.text = text
    await _key(KEY_ENTER)
    return not game.chat.visible


func _recorded(game: Node, line: String, start: int, length: int, color: Color) -> bool:
    var chat = game.chat
    var style: Dictionary = chat._entry_styles.back()
    return (not style.is_empty() and style.start == start and style.length == length and style.color == color
        and chat._entries.back() == line and chat._log.get_parsed_text().ends_with(line) and not chat._log.bbcode_enabled)


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("Local team QA", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game := await _open_world(id)
    if game == null:
        quit(2)
        return
    var chat = game.chat
    var bag: Array = game.inventory.serialize()
    var badge: Label = game.hud.get_node("LocalTeamBadge")
    _check(chat._command("help team").contains(Team.USAGE) and chat._command("team list") == "No teams in this world."
        and not badge.visible and not game.meta.has(Team.SAVE_KEY), "blank older save does not acquire team metadata or a badge")
    _check(await _submit(game, '/minecraft:team add scouts {"text":"Forest Scouts"}')
        and chat._entries.back() == "Team scouts created." and not badge.visible,
        "named squad created through real slash/Enter; add does not join implicitly")
    _check(chat._command("team add scouts").contains("already exists") and chat._command("team add bad:namespace").begins_with("Usage:")
        and chat._command("team list").contains("scouts · Forest Scouts"),
        "local listing, duplicate detection and small alphabetic IDs")
    _check(chat._command("team join scouts @a").begins_with("Usage:")
        and chat._command("team join scouts @s") == "You joined team scouts."
        and badge.is_visible_in_tree() and badge.text == "Team Forest Scouts · You",
        "real HUD shows sole local player membership")
    _check(chat._command('team modify scouts prefix {text:"[R] "}') == "Team scouts updated."
        and chat._command('team modify scouts suffix " [b]"') == "Team scouts updated."
        and chat._command("team modify scouts color red") == "Team scouts updated."
        and badge.text == "Team Forest Scouts · [R] You [b]" and badge.get_theme_color("font_color") == Color.html("ff5555"),
        "literal prefix/suffix and named color immediately update the existing HUD")
    for pair in [["pt_BR", "Equipe Forest Scouts · [R] Você [b]"],
            ["es", "Equipo Forest Scouts · [R] Tú [b]"], ["zh_CN", "队伍 Forest Scouts · [R] 你 [b]"]]:
        TranslationServer.set_locale(pair[0])
        await process_frame
        _check(badge.text == pair[1], "HUD identity localizes around literal affixes: " + pair[0])
    TranslationServer.set_locale("en")
    await process_frame
    var speaker := "[R] You [b]"
    var red := Color.html("ff5555")
    _check(await _submit(game, "[url]keep  this[/url]") and _recorded(game, speaker + ": [url]keep  this[/url]", 0, speaker.length(), red),
        "ordinary chat styles only the speaker; apparent markup and spaces remain literal")
    var said := "[" + speaker + "] a  b"
    _check(await _submit(game, "/say a  b") and _recorded(game, said, 1, speaker.length(), red)
        and game.hud._msg_box.get_child(-1).text == said, "submitted /say and visible HUD retain identity and message verbatim")
    _check(await _submit(game, "/execute if entity @s run say hello  there")
        and _recorded(game, "[" + speaker + "] hello  there", 1, speaker.length(), red),
        "nested /execute run /say preserves prefix, color span and raw message spacing")
    _check(chat._command("team modify scouts displayName Pine Detail") == "Team scouts updated."
        and badge.text == "Team Pine Detail · " + speaker and chat._command("team list scouts") == "Team Pine Detail (scouts): You (@s)",
        "friendly name edit reaches HUD and actual membership listing")

    var before: Dictionary = game.meta[Team.SAVE_KEY].duplicate(true)
    for command: String in [
        'team modify scouts prefix {"text":"link","clickEvent":{"action":"run_command","value":"x"}}',
        'team modify scouts suffix "https://link.example"',
        'team modify scouts suffix "Hi\\nDown"',
        'team modify scouts prefix "' + "x".repeat(17) + '"',
        'team modify scouts displayName ""',
    ]:
        _check(chat._command(command).contains("single-line literal") and game.meta[Team.SAVE_KEY] == before,
            "rejects rich action, link, line break, or text outside a bounded field")
    _check(chat._command("team modify scouts friendlyFire true").begins_with("Usage:")
        and chat._command("team modify scouts collisionRule never").begins_with("Usage:")
        and chat._command("team modify scouts color hex").contains("named team color"), "no unsupported or fictional multiplayer mechanics")
    _check(chat._command("team modify scouts color black") == "Team scouts updated."
        and await _submit(game, "/say dark") and _recorded(game, "[" + speaker + "] dark", 1, speaker.length(), Color.html("161616")),
        "dark color is rendered using a native readable background span")
    _check(chat._command("team modify scouts color reset") == "Team scouts updated."
        and chat._command("team modify scouts color red") == "Team scouts updated.",
        "color reset and subsequent named color are operable")

    for i in range(Team.MAX_TEAMS - 1):
        chat._command("team add group_%d" % i)
    _check(Team.read(game.meta).teams.size() == Team.MAX_TEAMS and chat._command("team add overflow").contains("Limit"),
        "registry cannot exceed the documented small bound")
    for i in range(Team.MAX_TEAMS - 1):
        chat._command("team remove group_%d" % i)
    _check(chat._command("team add miners") == "Team miners created." and chat._command("team join miners") == "You joined team miners."
        and chat._command("team list scouts").ends_with("no members")
        and chat._command("team leave @s") == "You left the team." and not badge.visible,
        "joining replaces membership; leave removes only that link and hides the badge")
    _check(chat._command("team join scouts") == "You joined team scouts." and badge.is_visible_in_tree(), "member rejoins without losing its style")

    game._lan_mode = true
    _check(chat._command("team leave @s").contains("single-player") and Team.presence(game).is_empty(), "LAN cannot access local teams")
    game._lan_mode = false
    game.hunger_games = true
    game.spectator = true
    _check(chat._command("team leave @s").contains("unavailable") and Team.presence(game).is_empty(), "challenge spectator cannot access local teams")
    game.hunger_games = false
    game.spectator = false
    _check(not game.creative and game.inventory.serialize() == bag and game.save_game(),
        "ordinary save succeeds; commands changed neither creative state nor inventory")
    root.get_node("Game").return_to_menu()
    await scene_changed
    game = await _open_world(id)
    if game == null:
        quit(2)
        return
    chat = game.chat
    badge = game.hud.get_node("LocalTeamBadge")
    _check(Team.read(game.meta).member == "scouts" and badge.is_visible_in_tree()
        and badge.text == "Team Pine Detail · " + speaker and badge.get_theme_color("font_color") == red
        and chat._command("team list scouts") == "Team Pine Detail (scouts): You (@s)",
        "same world reopens with team, the local member and name style")
    _check(chat._command("team remove scouts") == "Team scouts removed." and not badge.visible
        and Team.read(game.meta).member.is_empty() and Team.read(game.meta).teams.has("miners"),
        "removing current team drops membership and leaves other teams intact")
    _check(chat._command("team remove miners") == "Team miners removed." and not game.meta.has(Team.SAVE_KEY),
        "empty registry removes the optional metadata key")
    _check(await _submit(game, "/tellraw @s \"[b]literal[/b]\"") and chat._log.get_parsed_text().ends_with("[b]literal[/b]")
        and chat._entry_styles.back().is_empty(), "tellraw remains unstyled literal text even after team messages")
    for i in range(chat.HISTORY_LIMIT + 2):
        chat._record("QA plain %d" % i)
    _check(chat._entries.size() == chat.HISTORY_LIMIT and chat._entry_styles.size() == chat.HISTORY_LIMIT
        and chat._styled_entries == 0 and chat._log.get_parsed_text().ends_with("QA plain %d" % (chat.HISTORY_LIMIT + 1)),
        "style records stay aligned and ordinary log fast path returns after eviction")
    root.get_node("Game").return_to_menu()
    await scene_changed
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    print("TEAM CHECKS ", checks - failures, "/", checks)
    quit(int(failures > 0))
