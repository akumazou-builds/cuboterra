extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Spawn = preload("res://scripts/systems/command_spawn.gd")
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 25000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _arg(command: String, p: Vector3i) -> PackedStringArray:
    return [command, str(p.x), str(p.y), str(p.z)]


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA command spawn", 121126, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var actual_original: Vector3 = game.player.position
    var legacy: Array = game.meta["spawn"].duplicate()
    var origin := Vector3i(actual_original.floor())
    var world_point := Vector3i(origin.x + 3, 110, origin.z + 2)
    var own_point := world_point + Vector3i(3, 0, 0)
    var bad_point := own_point + Vector3i(1, 0, 0)
    for point in [world_point, own_point, bad_point]:
        game.world.set_block(point.x, point.y - 1, point.z, Ids.STONE)
    game.world.set_block(bad_point.x, bad_point.y, bad_point.z, Ids.WATER)
    game.chat._command(" ".join(_arg("setworldspawn", world_point)))
    _check(game.meta.get(Spawn.WORLD_KEY) == [world_point.x, world_point.y, world_point.z] and game.meta["spawn"] == legacy,
        "world spawn is real and leaves historical origin intact")
    game.player.teleport(Spawn.feet(own_point))
    game.chat._command(" ".join(["spawnpoint", "@s", "~", "~", "~"]))
    _check(game.meta.get(Spawn.PLAYER_KEY) == [own_point.x, own_point.y, own_point.z], "relative personal spawn uses the local player")
    var state: Array = game.meta.get(Spawn.PLAYER_KEY, []).duplicate()
    game.chat._command(" ".join(_arg("spawnpoint", bad_point)))
    game.chat._command(" ".join(["spawnpoint", "999900", "110", "999900"]))
    game.chat._command(" ".join(["spawnpoint", "@a"]))
    game.chat._command(" ".join(["spawnpoint", "4.5", "110", "0"]))
    _check(game.meta.get(Spawn.PLAYER_KEY) == state, "water, unloaded chunks, other targets and non-integer absolute coordinates are rejected")
    _check(Spawn.candidates({Spawn.PLAYER_KEY: [1, INF, 0], Spawn.WORLD_KEY: [0, 64, 0]}, true) == [Vector3i(0, 64, 0)],
        "malformed metadata falls back")
    game.player.teleport(actual_original)
    _check(game.save_game(), "normal manual save succeeds with both spawn points")
    manager.return_to_menu()
    await scene_changed
    if not manager.start_world(id):
        quit(2)
        return
    game = await _loaded()
    if game == null:
        quit(2)
        return
    _check(game.player.position.distance_to(actual_original) < 0.1 and Spawn.candidates(game.meta, true) == [own_point, world_point],
        "both points survive a reopen without moving a living player")
    game.stats.damage(100.0, true)
    _check(game.stats.dead and game._death.visible, "triggered actual player death")
    game._respawn()
    game = await _loaded()
    _check(game != null and game.player.position.distance_to(Spawn.feet(own_point)) < 0.1, "respawn honors personal spawn")
    if game == null:
        quit(2)
        return
    game.world.set_block(own_point.x, own_point.y, own_point.z, Ids.STONE)
    game.stats.damage(100.0, true)
    game._respawn()
    game = await _loaded()
    _check(game != null and game.player.position.distance_to(Spawn.feet(world_point)) < 0.1, "obstructed personal spawn falls back to world spawn")
    if game == null:
        quit(2)
        return
    game.world.set_block(world_point.x, world_point.y, world_point.z, Ids.STONE)
    game.stats.damage(100.0, true)
    game._respawn()
    game = await _loaded()
    _check(game != null and game.player.position.distance_to(actual_original) < 0.1,
        "obstructed checkpoints fall back to the historical spawn")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.2).timeout
    quit(int(failures > 0))
