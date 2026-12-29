extends SceneTree
## Real slash/Enter and saved-world creation UI, on a marked disposable profile.

const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const DefaultMode = preload("res://scripts/systems/command_default_gamemode.gd")
const MENU := "res://scenes/main_menu.tscn"
const WORLD := "res://scenes/game_world.tscn"
# Signed seed checks that reuse really preserves it, even outside menu normalization.
const SEED := -3_000_121_126

var total := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    total += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _wait_scene(path: String) -> Node:
    var timeout := Time.get_ticks_msec() + 40_000
    while Time.get_ticks_msec() < timeout:
        if is_instance_valid(current_scene) and current_scene.scene_file_path == path \
                and (path == MENU or current_scene.get("started")):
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
    var release := press.duplicate() as InputEventKey
    release.pressed = false
    Input.parse_input_event(release)
    await process_frame


func _submit(game: Node, text: String) -> String:
    await _key(KEY_SLASH, 47)
    if not game.chat.visible or not game.chat.input.has_focus():
        return ""
    game.chat.input.text = text
    await _key(KEY_ENTER)
    return game.chat._entries.back()


func _button(parent: Node, source_text: String) -> Button:
    for button in parent.find_children("*", "Button", true, false):
        if button.text == source_text:
            return button
    return null


func _snapshot(saves: Node, id: String) -> Dictionary:
    var base: String = saves.world_path(id)
    var bytes := {}
    for file in ["world.json", "world.json.bak", "entities.json"]:
        bytes[file] = FileAccess.get_file_as_bytes(base.path_join(file))
    for file in DirAccess.get_files_at(base.path_join("chunks")):
        bytes[file] = FileAccess.get_file_as_bytes(base.path_join("chunks").path_join(file))
    return bytes


func _exercise(saves: Node, manager: Node) -> bool:
    var id: String = saves.create_world("QA source world", SEED, Ids.MODE_SURVIVAL, 0, 3, 2.0)
    if id.is_empty() or not manager.start_world(id):
        return false
    var game := await _wait_scene(WORLD)
    if game == null:
        return false
    var saved_feet: Vector3 = game.player.position
    var point := Vector3i(saved_feet.floor()) + Vector3i(1, 20, 0)
    game.world.set_block(point.x, point.y, point.z, Ids.PLANKS)
    game.inventory.slots[12] = Stack.new(Ids.STONE, 23)
    game.stats.set_natural_regeneration(false)
    game.stats.health = 16.0
    game.stats.hunger = 1.0
    var response := await _submit(game, "/minecraft:defaultgamemode creative")
    _check(response.begins_with("Default for a new world with the same seed: Creative.")
        and game.meta[DefaultMode.SAVE_KEY] == Ids.MODE_CREATIVE, "real slash and Enter accepts Creative as the suggested start")
    _check(not game.player.creative and not game.creative and not game.interaction.creative
        and game.stats.enabled and game.meta["mode"] == Ids.MODE_SURVIVAL and game.stats.health == 16.0
        and game.inventory.slots[12].count == 23 and game.player.position.distance_to(saved_feet) < 0.25,
        "mode, stats, items and position of the actual player do not change")
    var prompts := {"en": "Usage:", "es": "Uso:", "pt_BR": "Uso:", "zh_CN": "用法："}
    for locale: String in prompts:
        TranslationServer.set_locale(locale)
        _check(game.chat._command("defaultgamemode adventure").begins_with(prompts[locale])
            and game.meta[DefaultMode.SAVE_KEY] == Ids.MODE_CREATIVE, "validation and translation in " + locale)
    TranslationServer.set_locale("en")
    _check((await _submit(game, "/defaultgamemode spectator")).begins_with("Usage:")
        and (await _submit(game, "/defaultgamemode survival @s")).begins_with("Usage:")
        and (await _submit(game, "/defaultgamemode")).begins_with("Usage:"),
        "no unsupported modes, selectors or ambiguous query alias")
    _check((await _submit(game, "/defaultgamemode survival")).contains("Survival")
        and not game.player.creative and (await _submit(game, "/defaultgamemode creative")).contains("Creative"),
        "both native modes are accepted without forcing a live gamemode")
    var guards: Array = []
    game._lan_mode = true
    guards.append(DefaultMode.apply(game, PackedStringArray(["defaultgamemode", "survival"])))
    game._lan_mode = false
    game.hunger_games = true
    guards.append(DefaultMode.apply(game, PackedStringArray(["defaultgamemode", "survival"])))
    game.hunger_games = false
    game.spectator = true
    guards.append(DefaultMode.apply(game, PackedStringArray(["defaultgamemode", "survival"])))
    game.spectator = false
    _check(guards == ["Command unavailable. Use /help.", "Command unavailable. Use /help.", "Command unavailable. Use /help."]
        and game.meta[DefaultMode.SAVE_KEY] == Ids.MODE_CREATIVE,
        "LAN, fixed Hunger Games and spectator cannot change the suggestion")
    await _submit(game, "/gamemode creative")
    var live_changed: bool = game.player.creative
    await _submit(game, "/gamemode survival")
    _check(live_changed and not game.player.creative and game.meta[DefaultMode.SAVE_KEY] == Ids.MODE_CREATIVE,
        "native /gamemode still changes this player and never replaces the independent saved setting")
    _check(game.save_game() and saves.load_meta(id)[DefaultMode.SAVE_KEY] == Ids.MODE_CREATIVE,
        "standard save persists the independent mode")
    manager.return_to_menu()
    await scene_changed
    if not manager.start_world(id):
        return false
    game = await _wait_scene(WORLD)
    if game == null:
        return false
    _check(game.world.region_chunks == 64 and game.meta.get("living_regions") == 1,
        "regiões de 64 chunks sobrevivem à recarga do mundo Estendido")
    _check(game.stats.enabled and not game.player.creative and game.inventory.slots[12].count == 23
        and game.world.get_block(point.x, point.y, point.z) == Ids.PLANKS,
        "real reopen preserves existing survival character and edited source terrain")
    manager.return_to_menu()
    await scene_changed
    var menu := await _wait_scene(MENU)
    if menu == null:
        return false
    var before := _snapshot(saves, id)
    var untouched_id: String = saves.create_world("QA old world", 121126, Ids.MODE_SURVIVAL, 0, 3)
    if untouched_id.is_empty():
        return false
    menu._show_info(saves.load_meta(untouched_id).merged({"id": untouched_id}))
    _check(not menu._info_seed_button.visible, "the saved-world UI doesn't change without an explicit setting")
    menu._dlg_info.hide()
    menu._show_info(saves.load_meta(id).merged({"id": id, DefaultMode.SAVE_KEY: "1"}, true))
    _check(not menu._info_seed_button.visible, "unknown or malformed stored modes do not offer a new-world action")
    menu._dlg_info.hide()
    menu._seed_random.button_pressed = true
    menu._seed_edit.text = "previous draft"
    menu._mode_opt.select(Ids.MODE_SURVIVAL)
    menu._biomes.select(0)
    menu._show_screen("worlds")
    var info: Button
    for card in menu._world_list.get_children():
        if not card.get_child(0).get_child(0).get_child(0).text == "QA source world":
            continue
        info = _button(card, "Informações")
    if info == null:
        return false
    info.pressed.emit()
    _check(menu._dlg_info.visible and menu._info_seed_button.visible
        and "Progress won't be copied." in menu._dlg_info.dialog_text, "world card shows the existing info dialog and explains the new world is separate")
    menu._info_seed_button.pressed.emit()
    _check(menu._screens["create"].visible and menu._seed_edit.text == str(SEED)
        and menu._mode_opt.selected == Ids.MODE_CREATIVE and menu._biomes.selected == 1
        and not menu._seed_random.button_pressed and menu._seed_edit.editable
        and not menu._dlg_info.visible and saves.list_worlds().size() == 2,
        "pressing the new-world shortcut only prefills ordinary creation; doesn't write")
    var back := _button(menu._screens["create"], "Voltar")
    if back == null:
        return false
    back.pressed.emit()
    _check(menu._screens["worlds"].visible and menu._seed_edit.text == "previous draft"
        and menu._mode_opt.selected == Ids.MODE_SURVIVAL and menu._biomes.selected == 0
        and menu._seed_random.button_pressed and not menu._seed_edit.editable and saves.list_worlds().size() == 2,
        "Back restores the previous form instead of changing regular Create World")
    menu._show_info(saves.load_meta(id).merged({"id": id}))
    menu._info_seed_button.pressed.emit()
    menu._name_edit.text = "QA independent creation"
    var create := _button(menu._screens["create"], "Criar mundo")
    if create == null:
        return false
    menu._rd_slider.value = 3
    create.pressed.emit()
    game = await _wait_scene(WORLD)
    if game == null:
        return false
    _check(game.world.region_chunks == 64 and game.world.render_distance == 3,
        "a criação pelo formulário mantém regiões de 64 chunks com distância ativa independente")
    _check(game.world_id != id and game.meta["seed"] == SEED and game.meta["biome_scale"] == 2.0
        and game.meta["mode"] == Ids.MODE_CREATIVE and game.creative and game.player.creative
        and game.interaction.creative and not game.stats.enabled,
        "confirming in the actual form starts a fresh native Creative player with the original signed seed")
    _check(game.inventory.count_of(Ids.STONE) == 0 and game.world.get_block(point.x, point.y, point.z) != Ids.PLANKS
        and game.save_game() and saves.list_worlds().size() == 3 and _snapshot(saves, id) == before,
        "new world doesn't inherit inventory or edited chunks and leaves all source save bytes unchanged")
    return true


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var marker := OS.get_environment("CUBOTERRA_DEFAULT_MODE_QA").simplify_path()
    if not marker.get_file().begins_with("default-mode-") or not profile.begins_with(marker + "/") \
            or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    if not await _exercise(root.get_node("SaveManager"), root.get_node("Game")):
        printerr("QA: could not complete the disposable worlds/UI test.")
        quit(2)
        return
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    print("DEFAULT GAME MODE CHECKS ", total - failures, "/", total)
    quit(int(failures != 0))
