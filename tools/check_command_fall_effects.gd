extends SceneTree
## Extra solo effects on the real player and world; only disposable profiles.
const Stats = preload("res://scripts/player/player_stats.gd")
const Ids = preload("res://scripts/core/ids.gd")
const DROP := Vector3(35.5, 106.0, 16.5)
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", label)


func _frames(count: int) -> void:
    for frame in count:
        await physics_frame


func _land(player, limit: int) -> int:
    for frame in limit:
        await physics_frame
        if player.body.on_floor:
            return frame + 1
    return -1


func _deadline_started(msec: int) -> bool:
    var deadline := Time.get_ticks_msec() + msec
    while (not is_instance_valid(current_scene) or current_scene.get("started") != true) and Time.get_ticks_msec() < deadline:
        await process_frame
    return is_instance_valid(current_scene) and current_scene.get("started") == true


func _run() -> void:
    var path := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not path.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(path + "/"):
        quit(2)
        return
    var st := Stats.new()
    st.hunger = 10.0
    st.exhaustion = 3.0
    _check(st.give_effect("saturation", 1.0, 2) and st.hunger == 13.0 and st.exhaustion == 0.0
        and st.effect_level("saturation") == -1, "Saturation replenishes hunger and clears exhaustion instantly")
    st.hunger = 18.0
    st.give_effect("saturation", 60.0, 4)
    _check(st.hunger == Stats.MAX_HUNGER and st.save_command_effects().is_empty(), "Saturation caps hunger and never saves as a timed effect")
    st.restore_command_effects({"saturation": {"seconds": 10.0, "amplifier": 1}})
    _check(st.effect_level("saturation") == -1, "Old or malformed state cannot turn Saturation into a timed effect")

    var save := root.get_node("SaveManager")
    var id: String = save.create_world("QA slow falling and saturation", 121126, Ids.MODE_SURVIVAL, 2, 3)
    var meta: Dictionary = save.load_meta(id)
    meta["player"] = {"pos": [DROP.x, DROP.y, DROP.z], "flying": false}
    save.save_meta(id, meta)
    if not root.get_node("Game").start_world(id) or not await _deadline_started(20000):
        quit(2)
        return
    var game = current_scene
    var player = game.player
    for x in range(34, 37):
        for z in range(15, 18):
            game.world.set_block(x, 95, z, Ids.STONE)
    game.stats.hunger = 10.0
    player.teleport(DROP)
    var ordinary := await _land(player, 150)
    _check(ordinary > 0 and game.stats.health < 20.0, "Ordinary drop reaches the ground with fall damage")
    game.stats.reset()
    game.stats.hunger = 10.0
    game.stats.give_effect("slow_falling", 24.0, 0)
    player.teleport(DROP)
    await _frames(60)
    var descent: float = player.global_position.y
    _check(descent > 102.0 and descent < DROP.y and not player.body.on_floor
        and player.velocity.y >= -2.001, "Slow Falling slows a real one-second descent")
    var slow := await _land(player, 340)
    _check(slow > ordinary and is_equal_approx(game.stats.health, 20.0), "Slow Falling prevents impact damage")
    player.teleport(DROP)
    await _frames(230)
    game.stats.clear_effect("slow_falling")
    var disabled := await _land(player, 110)
    _check(disabled > 0 and game.stats.health == 20.0, "Clearing near the ground does not retroactively restore protected fall distance")

    game.stats.give_effect("slow_falling", 24.0, 2)
    game.call("_leave_to_menu")
    var deadline := Time.get_ticks_msec() + 15000
    while (not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://scenes/main_menu.tscn") and Time.get_ticks_msec() < deadline:
        await process_frame
    var snapshot: Dictionary = save.load_meta(id).get("player", {}).get("command_effects", {})
    if not root.get_node("Game").start_world(id) or not await _deadline_started(20000):
        quit(2)
        return
    game = current_scene
    var left: float = game.stats.save_command_effects().get("slow_falling", {}).get("seconds", 0.0)
    _check(game.stats.effect_level("slow_falling") == 2 and left > 0.0
        and left <= snapshot.get("slow_falling", {}).get("seconds", 0.0), "Slow Falling persists with remaining duration and level")

    game.set_command_mode(true)
    game.stats.give_effect("resistance", 15.0, 4)
    _check(not game.stats.enabled and game.stats.kill() and game.stats.dead and game.stats.health == 0.0
        and game.stats.effect_level("slow_falling") == -1 and game._death.visible,
        "Explicit kill bypasses Creative and Resistance, clears effects, and opens the normal death screen")
    _check(not game.stats.kill(), "A dead player cannot be killed twice")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    print("COMMAND FALL EFFECT failures=", failures)
    quit(int(failures > 0))
