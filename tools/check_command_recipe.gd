extends SceneTree
## Headless real chat, inventory book and save/reopen. No recipe is stubbed.

const Ids = preload("res://scripts/core/ids.gd")
const Recipe = preload("res://scripts/systems/command_recipe.gd")
const Crafting = preload("res://scripts/systems/crafting_system.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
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


func _book(game: Node, marks: bool) -> bool:
    await _key(KEY_E)
    if not game.inv_ui.visible:
        return false
    game.inv_ui._shelf_button.button_pressed = true
    game.inv_ui._book_marks.button_pressed = marks
    await process_frame
    return game.inv_ui._book.is_visible_in_tree()


func _marked_rows(game: Node, item_id: int) -> int:
    var n := 0
    for row in game.inv_ui._book_list.get_children():
        if row is HBoxContainer:
            var title: Label = row.get_child(1).get_child(0)
            n += int(title.text.ends_with(" · #%d" % item_id))
    return n


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("Recipe bookmark QA", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game := await _open_world(id)
    if game == null:
        quit(2)
        return
    var inv = game.inv_ui
    var initial: Array = game.inventory.serialize()
    _check(not game.meta.has(Recipe.SAVE_KEY) and game.chat._command("help recipe").contains(Recipe.USAGE),
        "fresh unmodified world uses the old guide and /help lists bookmark syntax")
    await _key(KEY_SLASH, 47)
    var chat_focused: bool = game.chat.visible and game.chat.input.has_focus()
    if chat_focused:
        game.chat.input.text = "/recipe give @s minecraft:stick"
        await _key(KEY_ENTER)
    _check(chat_focused and not game.chat.visible and game.chat._entries.back() == "Recipe outputs bookmarked: 1."
        and Recipe.bookmarks(game.meta) == [Ids.STICK] and game.inventory.serialize() == initial,
        "true slash/Enter adds one bookmark, not one item")
    _check(game.chat._command("recipe give @s %d" % Ids.STICK) == "Recipe outputs bookmarked: 0.",
        "numeric alias is idempotent with /give item names")
    var shown := await _book(game, true)
    _check(shown and game.inventory.count_of(Ids.PLANKS) == 0 and _marked_rows(game, Ids.STICK) == 1
        and inv._book_heading.text == "Receitas marcadas" and inv._book_list.get_child(0).get_child(0).get_child(0).get_child_count() == 2,
        "inventory shows the actual column of two ingredient cells without owning any planks")
    inv._book_marks.button_pressed = false
    _check(_marked_rows(game, Ids.STICK) == 0 and inv._book_heading.text == "Receitas disponíveis",
        "separate default guide still shows only recipes with ingredients")
    inv.close()

    _check(game.chat._command("recipe give @s minecraft:oak_planks").ends_with("1."),
        "a second output is added via native alias")
    shown = await _book(game, true)
    _check(shown and _marked_rows(game, Ids.PLANKS) == 3 and _marked_rows(game, Ids.STICK) == 1,
        "multiple authentic recipes for one output all appear as real guide cards")
    _check(game.chat._command("recipe take @s %d" % Ids.STICK) == "Recipe outputs unbookmarked: 1."
        and _marked_rows(game, Ids.STICK) == 0 and _marked_rows(game, Ids.PLANKS) == 3,
        "taking removes only the specified bookmark and refreshes the open marked list")
    inv.close()

    var legitimate: Dictionary[int, bool] = {}
    var form_count := 0
    for form: Dictionary in Crafting.RECIPES:
        if form.id != Ids.PHILOSOPHER_STONE and ItemDB.is_valid(form.id):
            legitimate[form.id] = true
            form_count += 1
    _check(game.chat._command("recipe give @s *") == "Recipe outputs bookmarked: %d." % (legitimate.size() - 1)
        and Recipe.bookmarks(game.meta).size() == legitimate.size()
        and Recipe.forms(Recipe.bookmarks(game.meta)).size() == form_count
        and Ids.PHILOSOPHER_STONE not in Recipe.bookmarks(game.meta),
        "wildcard marks every regular output once, not the philosopher's stone")
    shown = await _book(game, true)
    _check(shown and inv._book_pages.is_visible_in_tree() and inv._book_list.get_child_count() == inv.BOOK_PAGE_SIZE
        and inv._book_previous.disabled and not inv._book_next.disabled, "bookmark wildcard uses a bounded paginated card view")
    inv._book_next.pressed.emit()
    _check(inv._book_page == 1 and not inv._book_previous.disabled and inv._book_page_label.text.begins_with("Page 2"),
        "next page is operable through its UI button")
    inv.close()

    var saved: Array[int] = Recipe.bookmarks(game.meta)
    _check(game.chat._command("recipe give @s %d" % Ids.PHILOSOPHER_STONE).contains("no regular recipe")
        and game.chat._command("recipe give @s minecraft:gold_ingot").contains("no regular recipe")
        and game.chat._command("recipe give @a stick").begins_with("Usage:")
        and Recipe.bookmarks(game.meta) == saved, "quest, smelting-only and other selectors do not alter bookmarks")
    game._lan_mode = true
    _check(game.chat._command("recipe take @s *").contains("single-player") and Recipe.bookmarks(game.meta) == saved,
        "LAN cannot change local-world bookmarks")
    game._lan_mode = false
    game.hunger_games = true
    game.spectator = true
    _check(game.chat._command("recipe take @s *").contains("unavailable") and Recipe.bookmarks(game.meta) == saved,
        "Hunger Games cannot change bookmarks")
    game.hunger_games = false
    game.spectator = false

    _check(game.chat._command("recipe take @s *") == "Recipe outputs unbookmarked: %d." % legitimate.size()
        and not game.meta.has(Recipe.SAVE_KEY) and game.inventory.serialize() == initial,
        "take wildcard clears the optional key, not the recipes or inventory")
    shown = await _book(game, true)
    _check(shown and inv._book_list.get_child(0).text.contains("/recipe give"), "empty marked tab explains how to mark")
    inv._shelf_button.button_pressed = false
    inv._craft_slots[0] = Stack.new(Ids.PLANKS, 1)
    inv._craft_slots[2] = Stack.new(Ids.PLANKS, 1)
    var crafted = inv._take_craft_result(null)
    _check(crafted != null and crafted.id == Ids.STICK and crafted.count == 4
        and inv._craft_slots[0] == null and inv._craft_slots[2] == null,
        "after taking the mark, ordinary manual crafting still consumes ingredients and gives four sticks")
    inv.close()

    _check(Recipe.bookmarks({Recipe.SAVE_KEY: [float(Ids.STICK), Ids.STICK, 4.5, 395, "stick", true, 9e23]}) == [Ids.STICK],
        "persisted data accepts integer JSON numbers and filters unsupported or duplicate flags")
    game.chat._command("recipe give @s stick")
    _check(game.save_game(), "bookmark travels through the normal world save")
    root.get_node("Game").return_to_menu()
    await scene_changed
    game = await _open_world(id)
    if game == null:
        quit(2)
        return
    shown = await _book(game, true)
    _check(shown and Recipe.bookmarks(game.meta) == [Ids.STICK] and _marked_rows(game, Ids.STICK) == 1,
        "reopening the same world restores the exact bookmark and actual missing-ingredient recipe card")
    game.inv_ui.close()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("RECIPE CHECKS ", checks - failures, "/", checks, " outputs=", legitimate.size(), " forms=", form_count)
    quit(int(failures > 0))
