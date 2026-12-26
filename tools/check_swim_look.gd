extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const ORIGIN := Vector3(35.5, 38.1, 16.5)
var failures := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)

func _key(code: Key, on: bool) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = on
    Input.parse_input_event(event)
    Input.flush_buffered_events()

func _swim(player: Node3D, pitch: float, sprint_key: Key, frames: int, forward := true) -> Vector3:
    player.teleport(ORIGIN)
    player.rotation.y = -PI / 2.0
    player.head.rotation.x = pitch
    _key(KEY_W, forward)
    if sprint_key != KEY_NONE:
        _key(sprint_key, true)
    for i in frames:
        await physics_frame
    _key(KEY_W, false)
    if sprint_key != KEY_NONE:
        _key(sprint_key, false)
    return player.global_position

func _run() -> void:
    var path := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var temporary := path.begins_with("/tmp/") or ("/qa/c-" in path and path.get_file().begins_with("c-"))
    if not temporary or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(path + "/"):
        quit(2)
        return
    var save := root.get_node("SaveManager")
    var id: String = save.create_world("QA nado pela mira", 121126, Ids.MODE_SURVIVAL, 2, 3)
    var meta: Dictionary = save.load_meta(id)
    meta["player"] = {"pos": [ORIGIN.x, ORIGIN.y, ORIGIN.z], "flying":false}
    save.save_meta(id, meta)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    var until := Time.get_ticks_msec() + 20000
    while (not is_instance_valid(current_scene) or current_scene.get("started") != true) and Time.get_ticks_msec() < until:
        await process_frame
    if not is_instance_valid(current_scene) or current_scene.get("started") != true:
        quit(2)
        return
    var game: Node = current_scene
    var p: Node3D = game.player
    # O subsolo da seed mudou. Monte uma piscina fechada, com superfície em Y 40.
    print("Terreno antes da piscina ",game.world.get_block(35,38,16)," ",game.world.get_block(36,38,16))
    for x in range(33,47):
        for z in range(14,19):
            for y in range(33,45):
                var wall := x in [33,46] or z in [14,18] or y == 33
                game.world.set_block(x,y,z,Ids.STONE if wall else (Ids.WATER if y<=40 else Ids.AIR))
    _check(game.world.water_contains(ORIGIN) and game.world.water_contains(ORIGIN+Vector3.UP*1.6),"piscina submersa")
    var up := await _swim(p, 0.63, KEY_CTRL, 70)
    _check(up.y > ORIGIN.y + 1.1 and up.x > ORIGIN.x + 1.5, "Ctrl+W olhando para cima avança e sobe: %s" % str(up))
    var down := await _swim(p, -0.63, KEY_CTRL, 55)
    _check(down.y < ORIGIN.y - .65 and down.x > ORIGIN.x + 1.25, "Ctrl+W olhando para baixo avança e mergulha: %s" % str(down))
    var normal := await _swim(p, 0.63, KEY_NONE, 55)
    _check(normal.y < ORIGIN.y and normal.x > ORIGIN.x + 1.4, "W sozinho não segue inclinação da mira: %s" % str(normal))
    var only := await _swim(p, 0.63, KEY_CTRL, 55, false)
    _check(only.y < ORIGIN.y and absf(only.x-ORIGIN.x) < .45, "Ctrl sozinho não arranca: %s" % str(only))
    var top := await _swim(p, 0.7, KEY_CTRL, 165)
    _check(top.y < 41.0 and p.in_water and top.y > 40.2, "mantém a superfície sem sair saltando: %s" % str(top))
    var settings := root.get_node("Settings")
    settings.rebind("sprint", KEY_R)
    var remapped := await _swim(p, 0.63, KEY_R, 70)
    _check(remapped.y > ORIGIN.y + 1.1 and remapped.x > ORIGIN.x + 1.5, "usa corrida remapeada: %s" % str(remapped))
    root.get_node("Sfx").stop_playback()
    print("SWIM LOOK failures=", failures)
    quit(int(failures > 0))
