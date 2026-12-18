extends SceneTree
## Effects under the real single-player scene and profile, plus bounded state probes.
const Stats = preload("res://scripts/player/player_stats.gd")
const Ids = preload("res://scripts/core/ids.gd")
const WATER := Vector3(35.5, 38.1, 16.5)
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _frames(count: int) -> void:
    for frame in count:
        await physics_frame


func _walk(player, origin: Vector3) -> float:
    player.teleport(origin)
    await _frames(6)
    Input.action_press("move_forward")
    await _frames(45)
    Input.action_release("move_forward")
    return player.global_position.distance_to(origin)


func _jump(player, origin: Vector3) -> float:
    player.teleport(origin)
    await _frames(8)
    Input.action_press("jump")
    var peak: float = origin.y
    for frame in 28:
        await physics_frame
        peak = maxf(peak, player.global_position.y)
    Input.action_release("jump")
    await _frames(36)
    return peak - origin.y


func _check_state() -> void:
    var st := Stats.new()
    _check(not st.give_effect("unsupported", 30.0) and not st.give_effect("speed", INF)
        and not st.give_effect("speed", 3601.0) and not st.give_effect("speed", 1.0, 5),
        "rejects invalid IDs, durations and amplifiers")
    st.health = 10.0
    _check(st.give_effect("instant_health", 1.0, 1) and st.health == 18.0
        and st.effect_level("instant_health") == -1, "instant healing applies once")
    _check(st.give_effect("instant_damage", 1.0, 1) and st.health == 6.0
        and st.effect_level("instant_damage") == -1, "instant damage applies once")
    st.reset()
    st.ward_seconds = 12.0
    st.give_effect("resistance", 12.0)
    _check(st.damage(5.0, true) and is_equal_approx(st.health, 16.0), "Resistance and Ward do not double-stack")
    st.give_effect("resistance", 12.0, 4)
    _check(not st.damage(5.0, true) and is_equal_approx(st.health, 16.0), "Resistance V prevents damage")
    st.clear_effect()
    _check(st.ward_seconds == 12.0 and st.effect_level("resistance") == -1, "clear preserves native Ward")
    st.reset()
    st.health = 4.0
    st.hunger = 10.0
    st.give_effect("regeneration", 3.0)
    st.tick(2.5, 2)
    _check(st.health == 5.0, "Regeneration heals on a timed pulse")
    st.clear_effect()
    st.give_effect("poison", 5.0, 4)
    st.tick(4.0, 2)
    _check(st.health == 1.0 and not st.dead, "Poison cannot kill even across several pulses")
    st.tick(1.0, 2)
    _check(st.effect_level("poison") == -1, "Expired effect removed from active state")
    st.give_effect("speed", 10.0, 2)
    st.tick(2.75, 2)
    var restored := Stats.new()
    restored.restore_command_effects(JSON.parse_string(JSON.stringify(st.save_command_effects())))
    _check(restored.effect_level("speed") == 2 and restored.save_command_effects().speed.seconds == 7.25,
        "JSON roundtrip preserves remaining time and amplifier")
    restored.restore_command_effects({"speed": {"seconds": INF, "amplifier": 0},
        "poison": {"seconds": 10.0, "amplifier": 1.5}, "unknown": {"seconds": 1.0, "amplifier": 0}})
    _check(restored.save_command_effects().is_empty(), "Restore rejects malformed or unknown effects")


func _run() -> void:
    _check_state()
    var path := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not path.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(path + "/"):
        quit(2)
        return
    var save := root.get_node("SaveManager")
    var id: String = save.create_world("QA command effects", 121126, Ids.MODE_SURVIVAL, 2, 3)
    var meta: Dictionary = save.load_meta(id)
    meta["player"] = {"pos": [WATER.x, WATER.y, WATER.z], "flying": false}
    save.save_meta(id, meta)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    var deadline := Time.get_ticks_msec() + 20000
    while (not is_instance_valid(current_scene) or current_scene.get("started") != true) and Time.get_ticks_msec() < deadline:
        await process_frame
    if not is_instance_valid(current_scene) or current_scene.get("started") != true:
        quit(2)
        return
    var game = current_scene
    var player = game.player
    for x in range(32, 40):
        for z in range(7, 23):
            game.world.set_block(x, 95, z, Ids.STONE)
    var origin := Vector3(35.5, 96.001, 16.5)
    player.rotation.y = 0.0
    var ordinary := await _walk(player, origin)
    game.stats.give_effect("speed", 8.0, 1)
    var fast := await _walk(player, origin)
    game.stats.clear_effect()
    game.stats.give_effect("slowness", 8.0, 1)
    var slow := await _walk(player, origin)
    _check(ordinary > 1.0 and fast > ordinary * 1.25 and slow < ordinary * 0.85,
        "Real walking distance responds to both effects: %.2f → %.2f / %.2f" % [ordinary, fast, slow])
    game.stats.clear_effect()
    var standard_jump := await _jump(player, origin)
    game.stats.give_effect("jump_boost", 8.0, 3)
    var better_jump := await _jump(player, origin)
    _check(standard_jump > 0.9 and better_jump > standard_jump + 0.35,
        "Real jump apex rises with the effect: %.2f → %.2f" % [standard_jump, better_jump])
    game.stats.clear_effect()
    game.stats.give_effect("water_breathing", 8.0)
    player.teleport(WATER)
    await _frames(55)
    _check(player.head_in_water and is_equal_approx(game.stats.air, 10.0), "Water breathing prevents actual air drain")
    game.stats.clear_effect()
    await _frames(45)
    _check(player.head_in_water and game.stats.air < 9.5, "Clearing water breathing restores ordinary air drain")
    game.stats.give_effect("water_breathing", 24.0, 0)
    game.stats.give_effect("jump_boost", 20.0, 2)
    game.stats.ward_seconds = 10.0
    game.call("_leave_to_menu")
    var until := Time.get_ticks_msec() + 15000
    while (not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://scenes/main_menu.tscn") and Time.get_ticks_msec() < until:
        await process_frame
    var player_save: Dictionary = save.load_meta(id).get("player", {})
    var command_save: Dictionary = player_save.get("command_effects", {})
    var ward_saved: float = float(player_save.get("brewing_effects", {}).get("ward", 0.0))
    _check(command_save.size() == 2 and ward_saved > 0.0, "Real save stores effects separately from native potions")
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    deadline = Time.get_ticks_msec() + 20000
    while (not is_instance_valid(current_scene) or current_scene.get("started") != true) and Time.get_ticks_msec() < deadline:
        await process_frame
    if not is_instance_valid(current_scene) or current_scene.get("started") != true:
        quit(2)
        return
    var reloaded = current_scene.stats
    var elapsed: float = reloaded.save_command_effects().get("jump_boost", {}).get("seconds", 0.0)
    var recorded: float = command_save.get("jump_boost", {}).get("seconds", 0.0)
    _check(reloaded.effect_level("jump_boost") == 2 and reloaded.can_breathe_underwater()
        and elapsed > 0.0 and elapsed <= recorded and reloaded.ward_seconds > 0.0 and reloaded.ward_seconds <= ward_saved,
        "Reopening the same world restores remaining times and amplifier")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("COMMAND EFFECT failures=", failures)
    quit(int(failures > 0))
