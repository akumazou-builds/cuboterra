extends SceneTree
## Exercises command input, in-world rewards, HUD and disk reopen in one solo world.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    passed += int(ok)
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _load(manager: Node, id: String) -> Node:
    if not manager.start_world(id):
        return null
    var deadline := Time.get_ticks_msec() + 35000
    while Time.get_ticks_msec() < deadline:
        await process_frame
        if is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and current_scene.get("started"):
            current_scene.set_gameplay(false)
            return current_scene
    return null


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var manager := root.get_node("Game")
    var id: String = root.get_node("SaveManager").create_world("QA experience", 121126, Ids.MODE_SURVIVAL, 0, 3)
    var game = await _load(manager, id)
    if game == null:
        quit(2)
        return
    var xp = game.experience
    var chat = game.chat
    _check(xp.level == 0 and xp.points == 0, "older metadata starts at zero")
    chat.open("/xp")
    var tab := InputEventKey.new()
    tab.pressed = true
    tab.physical_keycode = KEY_TAB
    _check(chat.handle_key(tab) and chat.input.text == "/xp ", "Tab recognizes the xp alias")
    chat.input.text = "/xp add @s 10 points"
    chat.input.text_submitted.emit(chat.input.text)
    _check(xp.level == 1 and xp.points == 3, "real chat input adds points and levels")
    _check("3" in chat._command("minecraft:experience query @p points"), "namespaced query reports points inside the current level")
    chat._command("xp set @a 9 points")
    _check(xp.level == 1 and xp.points == 3, "set points cannot exceed current level progress")
    chat._command("xp add @s -4")
    _check(xp.level == 0 and xp.points == 6, "negative points can take the player back one level")
    chat._command("xp set @s 0 points")
    var p: Vector3 = game.player.global_position
    var ore := Vector3i(floori(p.x) + 3, 94, floori(p.z))
    game.world.set_block(ore.x, ore.y, ore.z, Ids.DIAMOND_ORE)
    var inter = game.interaction
    inter.set_active_hand(root.get_node("Settings").preferred_hand)
    var slot: int = inter.active_slot()
    game.inventory.slots[slot] = Stack.new(Ids.PICK_WOOD, 1, 30)
    inter._break_block(ore)
    _check(xp.points == 0 and game.world.get_block(ore.x, ore.y, ore.z) == Ids.AIR, "wrong pick breaks but grants no diamond XP")
    game.world.set_block(ore.x, ore.y, ore.z, Ids.DIAMOND_ORE)
    game.inventory.slots[slot] = Stack.new(Ids.PICK_IRON, 1, 30)
    inter._break_block(ore)
    _check(xp.level == 0 and xp.points == 5, "valid ore extraction grants real XP")
    game.inventory.slots[slot] = Stack.new(Ids.SWORD_IRON, 1, 30)
    game.mobs.clear_all()
    for animal: Node in game.mobs.animals:
        if is_instance_valid(animal):
            animal.queue_free()
    game.mobs.animals.clear()
    var at: Vector3 = p + Vector3(0.0, 0.0, -2.1)
    var zombie: Node = game.mobs._new_hostile(at, false)
    zombie.set_physics_process(false)
    zombie.hp = 1.0
    inter.target = {}
    inter._try_attack_mob(p + Vector3.UP * 0.7, Vector3.FORWARD)
    _check(zombie.hp <= 0.0 and xp.level == 1 and xp.points == 3, "real player melee kill grants 5 XP")
    var snapshot: Dictionary = xp.save_state()
    chat._command("gamemode creative")
    game.world.set_block(ore.x, ore.y, ore.z, Ids.DIAMOND_ORE)
    inter._break_block(ore)
    _check(xp.save_state() == snapshot, "Creative mining does not award XP")
    chat._command("gamemode survival")
    game._lan_mode = true
    chat._command("xp add @s 10 levels")
    game._lan_mode = false
    game.solo_spectator = true
    chat._command("xp add @s 10 levels")
    game.solo_spectator = false
    _check(xp.save_state() == snapshot, "LAN and spectator cannot change XP by command")
    chat._command("kill @s")
    _check(game.stats.dead and xp.save_state() == snapshot, "XP does not disappear on death while there is no recovery mechanic")
    _check(game.save_game(), "save writes the world")
    manager.return_to_menu()
    await process_frame
    await process_frame
    game = await _load(manager, id)
    if game == null:
        quit(2)
        return
    _check(game.experience.save_state() == snapshot, "disk reopen after death restores level and partial progress")
    await process_frame
    var progress := game.hud.get_node_or_null("ExperienceProgress") as ProgressBar
    var meter_level := game.hud.get_node_or_null("ExperienceLevel") as Label
    _check(progress != null and progress.visible and progress.size.x > 0.0
        and int(progress.value) == 3 and int(progress.max_value) == 9
        and meter_level != null and meter_level.text == "1",
        "visible XP HUD shows level and progress accurately after re-opening")
    if DisplayServer.get_name() != "headless":
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png("user://xp-hud-window.png")
    root.get_node("Sfx").stop_playback()
    print("EXPERIENCE WORLD: ", passed, " PASS, ", failed, " FAIL")
    quit(int(failed > 0))
