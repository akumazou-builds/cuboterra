extends SceneTree
## A real solo world with native horses. QA controls their transform to
## verify reactive HUD direction and the lifetime of the selected marker.

const Ids = preload("res://scripts/core/ids.gd")
const Waypoint = preload("res://scripts/systems/command_waypoint.gd")
const TARGET := "@n[type=horse]"
const SET := "waypoint modify " + TARGET + " style set cuboterra:locator"
const RESET := "waypoint modify " + TARGET + " style reset"
const COLOR := "waypoint modify " + TARGET + " color "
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


func _add_horse(game: Node, dx: float, species: int = -1) -> Node3D:
    var p: Vector3 = game.player.global_position
    p.x += dx
    p.y = game.world.column_top(floori(p.x), floori(p.z)) + 1.002
    var horse: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE if species < 0 else species, p, {"persistent": true})
    if is_instance_valid(horse):
        horse.set_physics_process(false)
    return horse


func _sync() -> void:
    await physics_frame
    await process_frame
    await process_frame


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("Waypoints QA", 121126, Ids.MODE_CREATIVE, 0, 3)
    var game := await _open_world(id)
    if game == null:
        quit(2)
        return
    _check(game.chat._command("waypoint list") == "No horse is being tracked."
        and not game.hud.has_node(Waypoint.NODE_NAME) and game.chat._command("help waypoint").contains(Waypoint.USAGE),
        "/waypoint is discoverable; using list alone creates no tracker")
    var near := _add_horse(game, 3.0)
    var far := _add_horse(game, 11.0, game.mobs.Animal.Kind.PONY)
    if near == null or far == null:
        quit(2)
        return
    var unchanged_meta: Dictionary = game.meta.duplicate(true)
    _check(game.chat._command(COLOR + "red").contains("Enable this horse locator") and not game.hud.has_node(Waypoint.NODE_NAME),
        "color cannot opt the player in implicitly")
    await _key(KEY_SLASH, 47)
    var chat_focused: bool = game.chat.visible and game.chat.input.has_focus()
    if chat_focused:
        game.chat.input.text = "/" + SET
        await _key(KEY_ENTER)
    var locator = game.hud.get_node_or_null(Waypoint.NODE_NAME)
    _check(chat_focused and not game.chat.visible and is_instance_valid(locator)
        and locator.is_visible_in_tree() and locator._target == near and locator._caption.text.begins_with("Horse"),
        "real slash/Enter selects closest loaded horse and creates a visible HUD locator")
    if not is_instance_valid(locator):
        quit(1)
        return
    _check(is_instance_valid(locator._camera_watch) and is_instance_valid(locator._horse_watch)
        and locator._target != far and not locator.is_processing(), "one horse, transform notification watchers, no polling")
    _check(game.chat._command("waypoint list") == locator._caption.text, "list reports the actual selected entity and distance")
    var before_angle: int = locator._last_witness.x
    game.player.rotation.y += PI / 2.0
    await _sync()
    _check(locator._last_witness.x != before_angle, "camera yaw change updates the HUD bearing without a periodic scan")
    var before_dist: int = locator._last_witness.y
    near.global_position += Vector3(3.0, 0.0, 0.0)
    near.body.pos = near.global_position
    await _sync()
    _check(locator._last_witness.y > before_dist and locator._target == near,
        "native horse transform change updates the HUD distance")
    _check(game.chat._command(COLOR + "red") == "Locator color updated."
        and locator._arrow.tint == Color.html("ff5555"), "named Java color affects actual marker")
    _check(game.chat._command(COLOR + "hex #41AAFF") == "Locator color updated."
        and locator._arrow.tint == Color.html("41aaff"), "hex color affects actual marker")
    _check(game.chat._command(COLOR + "hex nope").contains("hex RRGGBB")
        and locator._arrow.tint == Color.html("41aaff"), "malformed color leaves current marker unchanged")
    _check(game.chat._command(COLOR + "reset") == "Locator color updated."
        and locator._arrow.tint == Waypoint.DEFAULT_COLOR, "color reset restores original marker color")
    _check(game.chat._command("waypoint modify @s style set cuboterra:locator").begins_with("Usage:")
        and game.chat._command("waypoint modify " + TARGET + " style set minecraft:default").contains("available style")
        and locator._target == near, "unsupported entity selectors and styles cannot alter the tracker")

    game._lan_mode = true
    _check(game.chat._command(RESET).contains("single-player") and game.hud.has_node(Waypoint.NODE_NAME), "LAN commands blocked")
    game._lan_mode = false
    game.hunger_games = true
    game.spectator = true
    _check(game.chat._command(RESET).contains("unavailable") and game.hud.has_node(Waypoint.NODE_NAME), "Hunger Games commands blocked")
    game.hunger_games = false
    game.spectator = false
    var old_camera: Node3D = locator._camera_watch
    var old_horse: Node3D = locator._horse_watch
    _check(game.chat._command(RESET) == "Horse locator removed." and not locator.visible,
        "style reset opts out immediately")
    await _sync()
    _check(not is_instance_valid(locator) and not is_instance_valid(old_camera) and not is_instance_valid(old_horse)
        and not game.hud.has_node(Waypoint.NODE_NAME) and game.meta == unchanged_meta,
        "opt-out frees HUD and both observers, leaving world metadata unchanged")

    game.chat._command(SET)
    locator = game.hud.get_node_or_null(Waypoint.NODE_NAME)
    near.queue_free()
    await _sync()
    _check(not is_instance_valid(locator) and game.chat._command("waypoint list") == "No horse is being tracked.",
        "selected entity removal clears locator instead of silently switching horse")
    _check(game.chat._command(SET).begins_with("Pony") and game.hud.get_node(Waypoint.NODE_NAME)._target == far,
        "an explicit new selection can track the pony")
    _check(game.save_game(), "ordinary save succeeds without locator data")
    root.get_node("Game").return_to_menu()
    await scene_changed
    game = await _open_world(id)
    if game == null:
        quit(2)
        return
    _check(not game.hud.has_node(Waypoint.NODE_NAME) and game.chat._command("waypoint list") == "No horse is being tracked.",
        "locators are session-local and are not activated on reopening the world")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("WAYPOINT CHECKS ", checks - failures, "/", checks)
    quit(int(failures > 0))
