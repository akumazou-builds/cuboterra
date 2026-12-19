extends SceneTree
## Uses live chat and player collisions, in worlds isolated under /tmp.

const Ids = preload("res://scripts/core/ids.gd")
const Rules = preload("res://scripts/systems/command_game_rules.gd")
const Spawn = preload("res://scripts/systems/command_spawn.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const BOOTS := Ids.ARMOR_FIRST + Ids.ARMOR_PIECES + 3

var _checks := 0
var _failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    _checks += 1
    _failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _wait_world(id: String) -> Node:
    var deadline := Time.get_ticks_msec() + 40000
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
    var release := press.duplicate() as InputEventKey
    release.pressed = false
    Input.parse_input_event(release)
    await process_frame


func _submit(game: Node, command: String) -> String:
    await _key(KEY_SLASH, 47)
    if not game.chat.visible or not game.chat.input.has_focus():
        return ""
    game.chat.input.text = command
    await _key(KEY_ENTER)
    return game.chat._entries.back()


func _fall(game: Node, start: Vector3) -> Dictionary:
    game.stats.reset()
    game.stats.hunger = 10.0
    var player = game.player
    var trace := {"distance": -1.0, "damage": 0.0, "hits": 0, "impact_pose": false}
    var landed := func(distance: float):
        trace.distance = distance
        trace.impact_pose = player._landing > 0.0
    var hurt := func():
        trace.damage = 20.0 - game.stats.health
        trace.hits += 1
    player.landed.connect(landed)
    player.hurt.connect(hurt)
    player.teleport(start)
    for i in 150:
        await physics_frame
        if trace.distance > 0.0 and player.body.on_floor:
            break
    player.landed.disconnect(landed)
    player.hurt.disconnect(hurt)
    trace.on_floor = player.body.on_floor
    print("PHYSICAL FALL ", trace)
    return trace


func _start_application(saves: Node, manager: Node) -> bool:
    var id: String = saves.create_world("Survival rule QA", 121126, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not manager.start_world(id):
        return false
    var game := await _wait_world(id)
    if game == null:
        return false
    var origin := Vector3i(game.player.position.floor())
    origin.y = 99
    var personal := origin + Vector3i(-4, 0, 2)
    var world_point := origin + Vector3i(5, 0, -1)
    for x in range(-6, 8):
        for z in range(-4, 5):
            game.world.set_block(origin.x + x, 98, origin.z + z, Ids.STONE)
    game.player.teleport(Spawn.feet(origin))
    _check(not game.meta.has(Rules.SAVE_KEY) and game.player.fall_damage_enabled and not game.immediate_respawn_enabled,
        "legacy manifests retain fall damage and manual respawn defaults")
    _check(Rules._rules({Rules.SAVE_KEY: {"fall_damage": "false", "immediate_respawn": 1}}) == Rules.DEFAULTS,
        "malformed saved values are neither coerced nor enabled")
    var list := await _submit(game, "/gamerule")
    _check("minecraft:fall_damage" in list and "minecraft:immediate_respawn" in list and not "respawn_radius" in list,
        "both names are discoverable via actual slash and Enter")
    var local_usage := {"en": "Usage:", "es": "Uso:", "pt_BR": "Uso:", "zh_CN": "用法："}
    for locale: String in local_usage:
        TranslationServer.set_locale(locale)
        _check(game.chat._command("gamerule minecraft:fall_damage 1").begins_with(local_usage[locale])
            and not game.meta.has(Rules.SAVE_KEY), "invalid values do not save and return usage in " + locale)
    TranslationServer.set_locale("en")

    var feet := Spawn.feet(origin)
    var high := feet + Vector3.UP * 9.98
    var enabled := await _fall(game, high)
    _check(enabled.on_floor and enabled.impact_pose and enabled.hits == 1 and is_equal_approx(enabled.damage, 7.0),
        "ordinary ten-block collision activates landing and damages 7 by default")
    _check(await _submit(game, "/gamerule minecraft:fall_damage false") == "minecraft:fall_damage = false",
        "canonical boolean toggles fall damage")
    var disabled := await _fall(game, high)
    _check(disabled.on_floor and disabled.impact_pose and disabled.hits == 0 and disabled.damage == 0.0
        and is_equal_approx(disabled.distance, enabled.distance), "false suppresses only the physical fall damage, not landing or animation")
    game.stats.reset()
    game.player.take_damage(5.0)
    _check(game.stats.health == 15.0, "the same toggle leaves native attacks unchanged")
    _check(await _submit(game, "/gamerule fallDamage true") == "minecraft:fall_damage = true",
        "legacy fallDamage alias maps to the canonical rule")
    var short := await _fall(game, feet + Vector3.UP * 1.98)
    _check(short.on_floor and short.impact_pose and short.hits == 0 and short.distance < 3.0,
        "enabled fall damage retains the safe short-fall threshold")
    var boots := Stack.new(BOOTS, 1, 40, 0, "", 0, 4)
    game.inventory.slots[game.inventory.EQUIPPED_SIZE - 1] = boots
    var enchanted := await _fall(game, high)
    _check(enchanted.on_floor and enchanted.hits == 1 and is_equal_approx(enchanted.damage, 3.64) and boots.durability == 40,
        "reenabled falls still use the existing worn Feather Falling IV reduction")

    await _submit(game, "/spawnpoint @s %d %d %d" % [personal.x, personal.y, personal.z])
    await _submit(game, "/setworldspawn %d %d %d" % [world_point.x, world_point.y, world_point.z])
    _check(Spawn.candidates(game.meta, true) == [personal, world_point], "native checkpoints configured through chat")
    game.stats.invuln = 0.0
    game.player.take_damage(100.0)
    for i in 3:
        await process_frame
    _check(game.stats.dead and game._death.visible and not game._loading.visible and game.action_stats["Mortes"] == 1,
        "by default a genuine native death stays on the death screen and counts once")
    var respawn_button: Button = game._death.get_child(1).get_child(1)
    respawn_button.pressed.emit()
    game = await _wait_world(id)
    if game == null:
        return false
    _check(game.player.position.distance_to(Spawn.feet(personal)) < 0.1 and game.player.input_enabled and not game.stats.dead,
        "unchanged native manual button returns to the personal point")
    _check(await _submit(game, "/gamerule doImmediateRespawn true") == "minecraft:immediate_respawn = true"
        and game.immediate_respawn_enabled, "legacy alias enables immediate respawn")
    _check(await _submit(game, "/gamerule minecraft:immediate_respawn") == "minecraft:immediate_respawn = true",
        "direct query returns the persisted value")
    await _submit(game, "/gamerule fall_damage false")
    game.player.teleport(feet)
    var horse: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, feet + Vector3.RIGHT * 2.0)
    if not is_instance_valid(horse):
        return false
    horse.equip_saddle()
    horse.set_physics_process(false)
    horse.cargo[0] = Stack.new(Ids.STONE, 7)
    game.inventory.slots[12] = Stack.new(Ids.APPLE, 3)
    await _submit(game, "/ride @s mount @e[type=horse,sort=nearest,limit=1]")
    var shown := await _submit(game, "/dialog show @s cuboterra:world_status")
    await _key(KEY_SLASH, 47)
    _check(game.player.mount == horse and horse.rider == game.player and shown == "Dialog opened."
        and game.command_dialog.visible and game.chat.input.has_focus(),
        "native mount, dialog and chat are genuinely open before death")
    var trace := {"overlay": false, "loading_save": false, "saw_dead": false, "died_signals": 0, "position": []}
    game._death.visibility_changed.connect(func() -> void: trace.overlay = trace.overlay or game._death.visible)
    game._loading.visibility_changed.connect(func() -> void:
        if game._loading.visible:
            var saved := bool(game.save_game())
            var dead_player: Dictionary = saves.load_meta(id).get("player", {})
            trace.loading_save = saved and bool(dead_player.get("dead")) and int(saves.load_meta(id)["statistics"]["Mortes"]) == 2
            trace.position = dead_player.get("pos", [])
    , CONNECT_ONE_SHOT)
    game.stats.died.connect(func():
        trace.died_signals += 1
        trace.saw_dead = game.stats.dead and game.stats.health == 0.0 and not game.player.input_enabled
    )
    game.player.take_damage(100.0)
    _check(trace.saw_dead and trace.died_signals == 1 and not game.chat.visible and not game.command_dialog.visible
        and not game.chat.input.has_focus() and not game._death.visible, "immediate mode still emits genuine death and dismisses UI without showing death screen")
    await process_frame
    game = await _wait_world(id)
    if game == null:
        return false
    _check(not trace.overlay and trace.loading_save and not trace.position.is_empty() and trace.died_signals == 1
        and game.action_stats["Mortes"] == 2, "normal loading/save transition preserves pending death and exactly one death count")
    _check(not game.stats.dead and game.stats.health == 20.0 and game.player.input_enabled and not game.player.frozen
        and game.player.position.distance_to(Spawn.feet(personal)) < 0.1 and game.player.mount == null
        and is_instance_valid(horse) and horse.rider == null and horse.cargo[0].count == 7,
        "safe personal respawn without a click dismounts cleanly and retains saddle cargo")
    _check(game.inventory.slots[12].id == Ids.APPLE and game.inventory.slots[12].count == 3 and game.save_game()
        and not saves.load_meta(id)["player"]["dead"], "alive respawn checkpoints through normal save with inventory intact")

    manager.return_to_menu()
    await scene_changed
    if not manager.start_world(id):
        return false
    game = await _wait_world(id)
    if game == null:
        return false
    _check(not game.player.fall_damage_enabled and game.immediate_respawn_enabled and game.action_stats["Mortes"] == 2
        and game.player.position.distance_to(Spawn.feet(personal)) < 0.1, "reopening restores both actual runtime flags, count and location")
    var saved_fall := await _fall(game, high)
    _check(saved_fall.on_floor and saved_fall.impact_pose and saved_fall.hits == 0, "disabled rule still protects a real fall after reopening")
    var bed_head := origin + Vector3i(0, 0, 3)
    var bed_foot := bed_head + Ids.BED_DIR[0] as Vector3i
    game.world.set_block(bed_head.x, bed_head.y, bed_head.z, Ids.BED)
    game.world.set_block(bed_foot.x, bed_foot.y, bed_foot.z, Ids.BED_END)
    await _submit(game, "/gamerule advance_time false")
    game.sky.time_of_day = 0.87
    game.world.set_block(personal.x, personal.y, personal.z, Ids.STONE)
    var camera_before: Transform3D = game.player.camera.transform
    game.interaction._rest(bed_head, Ids.BED)
    _check(game.interaction.resting_head == bed_head and game.player.frozen and not game.player.input_enabled,
        "native bed poses are active before a lethal attack")
    game.player.take_damage(100.0)
    await process_frame
    _check(game._immediate_respawn_pending and game.stats.dead and not game._death.visible,
        "death during sleep waits for native camera cleanup without a death prompt")
    var deadline := Time.get_ticks_msec() + 5000
    while game.stats.dead and Time.get_ticks_msec() < deadline:
        await process_frame
    game = await _wait_world(id)
    if game == null:
        return false
    _check(not game.stats.dead and game.player.position.distance_to(Spawn.feet(world_point)) < 0.1
        and game.interaction.resting_head.y < 0 and game.player.camera.transform.is_equal_approx(camera_before)
        and game.player.input_enabled and is_equal_approx(game.sky.time_of_day, 0.87),
        "bed cleanup cannot leak stale pose/input or advance time; blocked personal spawn falls back safely")

    _check(await _submit(game, "/gamerule minecraft:immediate_respawn false") == "minecraft:immediate_respawn = false",
        "modern form can opt out again")
    var manual_kill := await _submit(game, "/kill @s")
    _check(manual_kill == "You died." and game.stats.dead and game._death.visible,
        "lethal chat command no longer skips death screen after opting out")
    respawn_button = game._death.get_child(1).get_child(1)
    respawn_button.pressed.emit()
    game = await _wait_world(id)
    if game == null:
        return false
    await _submit(game, "/gamerule minecraft:immediate_respawn true")
    var automatic_kill := await _submit(game, "/kill @s")
    await process_frame
    game = await _wait_world(id)
    if game == null:
        return false
    _check(automatic_kill == "You died." and not game.stats.dead and not game._death.visible
        and game.player.input_enabled and game.action_stats["Mortes"] == 5,
        "lethal chat command still reports and counts the death, without leaving closed chat or loading reentrancy")

    var home: Vector2i = game._spawn_xz
    var home_chunk := Vector2i(home.x >> 4, home.y >> 4)
    if game.world.chunks.has(home_chunk):
        # Deliberately leave neither checkpoint nor any ground in the native
        # 13×13 search suitable for a standing player within the world bounds.
        game.world.set_block(world_point.x, world_point.y, world_point.z, Ids.STONE)
        for x in range(home.x - 6, home.x + 7):
            for z in range(home.y - 6, home.y + 7):
                game.world.set_block(x, 127, z, Ids.STONE)
        game.player.take_damage(100.0)
        await process_frame
        game = await _wait_world(id)
        if game == null:
            return false
        _check(game.stats.dead and game._death_problem.visible and game._death.visible and not game.player.input_enabled
            and game.action_stats["Mortes"] == 6 and not game._immediate_respawn_pending,
            "if all native candidates are obstructed, one death remains on the actionable screen with no automatic loop")
    else:
        _check(false, "test historical spawn is loaded")
    _check(game.save_game() and saves.load_meta(id)["player"]["dead"], "manual save of unsuccessful revival does not manufacture a living player")
    # A saved crafting cursor is normally returned when a safe spawn loads;
    # keep it recoverable if that startup cannot yet complete.
    var dead_meta: Dictionary = saves.load_meta(id)
    dead_meta["player"]["craft_recovery"] = [[Ids.BERRIES, 2, 0, 0]]
    if not saves.save_meta(id, dead_meta):
        return false
    var expected_recovery: Array = saves.load_meta(id)["player"]["craft_recovery"]
    manager.return_to_menu()
    await scene_changed
    if not manager.start_world(id):
        return false
    game = await _wait_world(id)
    if game == null:
        return false
    var resaved: bool = game.save_game()
    var result_meta: Dictionary = saves.load_meta(id)
    var recovery: Array = result_meta["player"]["craft_recovery"]
    print("REOPEN BLOCKED ", [game.stats.dead, game._death_problem.visible, game.player.input_enabled,
        game.action_stats["Mortes"], resaved, recovery])
    _check(game.stats.dead and game._death_problem.visible and not game.player.input_enabled
        and game.action_stats["Mortes"] == 6 and resaved
        and recovery == expected_recovery,
        "a previously saved death revalidates without recounting or losing saved crafting cursor")
    respawn_button = game._death.get_child(1).get_child(1)
    respawn_button.pressed.emit()
    game = await _wait_world(id)
    if game == null:
        return false
    _check(game.stats.dead and game._death_problem.visible and game.action_stats["Mortes"] == 6,
        "retry does not bypass safety or count a second death if both checkpoints and fallback remain blocked")
    game.world.set_block(world_point.x, world_point.y, world_point.z, Ids.AIR)
    respawn_button = game._death.get_child(1).get_child(1)
    respawn_button.pressed.emit()
    game = await _wait_world(id)
    if game == null:
        return false
    _check(not game.stats.dead and game.player.position.distance_to(Spawn.feet(world_point)) < 0.1
        and game._craft_recovery.is_empty() and game.inventory.count_of(Ids.BERRIES) == 2,
        "retry at a repaired point safely restores control and previously pending crafting items")
    manager.return_to_menu()
    await scene_changed
    var hg_id: String = saves.create_world("Protected Hunger Games", 121126, Ids.MODE_HG, 0, 3)
    var hg_meta: Dictionary = saves.load_meta(hg_id)
    hg_meta[Rules.SAVE_KEY] = {"immediate_respawn": true, "fall_damage": false}
    if not saves.save_meta(hg_id, hg_meta) or not manager.start_world(hg_id):
        return false
    var hg := await _wait_world(hg_id)
    if hg == null:
        return false
    _check(not hg.immediate_respawn_enabled and hg.player.fall_damage_enabled, "native Hunger Games ignores imported solo rule metadata")
    hg.player.take_damage(100.0)
    _check(hg.stats.dead and hg.spectator and hg.player.spectator and hg.player.flying
        and not hg._immediate_respawn_pending and not hg._death.visible, "genuine Hunger Games death still ends participation as a spectator")
    return true


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.get_node("Settings").set_language("en")
    if not await _start_application(root.get_node("SaveManager"), root.get_node("Game")):
        printerr("Survival rule test stopped before its final milestone.")
        quit(2)
        return
    root.get_node("Sfx").stop_playback()
    await create_timer(0.25).timeout
    print("RESPAWN RULE CHECKS ", _checks - _failures, "/", _checks)
    quit(int(_failures > 0))
