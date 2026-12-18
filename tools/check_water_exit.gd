extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 121126

func _initialize() -> void:
    _run.call_deferred()

func _key(code: Key, on: bool) -> void:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.pressed = on
    Input.parse_input_event(event)
    Input.flush_buffered_events()

func _sample(game: Node3D, use_space: bool) -> Dictionary:
    var p: Node3D = game.player
    p.teleport(Vector3(36.25,40.4,16.5))
    var load_limit := Time.get_ticks_msec() + 6000
    while game.world.get_block(36,40,16) < 0 and Time.get_ticks_msec() < load_limit:
        await physics_frame
    var water_y := -1
    for y in range(45,32,-1):
        if Ids.is_water(game.world.get_block(36,y,16)):
            water_y = y
            break
    if water_y < 0:
        return {"no_fixture":true}
    p.teleport(Vector3(36.25,float(water_y)+0.55,16.5))
    p.rotation.y = -PI/2
    for i in 5:
        await physics_frame
    _key(KEY_W,true)
    _key(KEY_SPACE,use_space)
    var peak_y := -INF
    var wet := 0
    var above_water := 0
    var impulse_hits := 0
    var prev_y_velocity := 0.0
    var samples: Array = []
    for i in 180:
        await physics_frame
        var pos: Vector3 = p.global_position
        peak_y = maxf(peak_y,pos.y)
        wet += int(p.in_water)
        above_water += int(pos.y > water_y + 1.5 and Ids.is_water(game.world.get_block(floori(pos.x),water_y,floori(pos.z))))
        if p.velocity.y > 5.8 and prev_y_velocity < 4.5:
            impulse_hits += 1
            samples.append(pos)
        prev_y_velocity = p.velocity.y
    _key(KEY_W,false)
    _key(KEY_SPACE,false)
    return {"water_top_cell":water_y,"peak_y":peak_y,"wet_ticks":wet,"open_water_air_ticks":above_water,"impulses_y_over_5.8":impulse_hits,"pulse_positions":samples,"end":p.global_position}

func _natural_corner(game: Node3D) -> bool:
    var p: Node3D = game.player
    p.teleport(Vector3(1.699, 40.60, 1.699))
    p.rotation.y = atan2(-18.8, -14.8)
    await physics_frame
    await physics_frame
    var began_wet: bool = p.in_water
    _key(KEY_W, true)
    _key(KEY_SPACE, true)
    for i in 160:
        await physics_frame
    _key(KEY_W, false)
    _key(KEY_SPACE, false)
    print("Quina natural W+Espaço: ", p.global_position, " seco=", not p.in_water)
    return began_wet and not p.in_water and p.global_position.z >= 2.2


func _natural_shore(game: Node3D) -> bool:
    var p: Node3D = game.player
    p.teleport(Vector3(50.25, 40.5, 16.5))
    p.rotation.y = -PI / 2.0
    await physics_frame
    await physics_frame
    var began_wet: bool = p.in_water
    _key(KEY_W, true)
    _key(KEY_SPACE, true)
    for i in 300:
        await physics_frame
    _key(KEY_W, false)
    _key(KEY_SPACE, false)
    print("Margem natural W+Espaço: ", p.global_position, " seco=", not p.in_water, " início molhado=", began_wet)
    return began_wet and p.global_position.x >= 55.5 and not p.in_water


func _shore(game: Node3D) -> bool:
    var p: Node3D = game.player
    var w: Node3D = game.world
    for x in range(24, 34):
        for z in range(13, 20):
            w.set_block(x, 103, z, Ids.STONE)
            var wall := x >= 30 or z in [13, 19] or x == 24
            w.set_block(x, 104, z, Ids.STONE if wall else Ids.WATER)
            w.set_block(x, 105, z, Ids.STONE if wall else Ids.AIR)
    p.teleport(Vector3(27.25, 104.4, 16.5))
    p.rotation.y = -PI/2.0
    _key(KEY_W, true)
    _key(KEY_SPACE, true)
    for i in 120:
        await physics_frame
    _key(KEY_W, false)
    _key(KEY_SPACE, false)
    var landed: bool = p.global_position.x >= 31.8 and p.global_position.y >= 106.0 and not p.in_water
    print("Margem W+Espaço (piso a mais de 1 bloco dos pés na superfície): ", p.global_position, " seco=", not p.in_water)
    return landed


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var id: String = root.get_node("SaveManager").create_world("QA mola aquática",SEED,Ids.MODE_SURVIVAL,2,4)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    var deadline := Time.get_ticks_msec() + 30000
    while (not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://scenes/game_world.tscn" or not current_scene.get("started")) and Time.get_ticks_msec() < deadline:
        await process_frame
    var game: Node3D = current_scene
    if game == null or not game.get("started"):
        quit(2)
        return
    print("OPEN WATER fixture seed=%d normal=%d" % [SEED,game.difficulty])
    var normal := await _sample(game,false)
    var jump := await _sample(game,true)
    print("W only: ",normal)
    print("W+space: ",jump)
    var stays_in_water: bool = (jump.get("open_water_air_ticks", 999) == 0
        and jump.get("impulses_y_over_5.8", 999) == 0 and normal.get("impulses_y_over_5.8", 999) == 0)
    print("PASS" if stays_in_water else "FAIL", " mar aberto sem saltos repetidos")
    var corner: bool = await _natural_corner(game)
    print("PASS" if corner else "FAIL", " saída diagonal pela quina natural")
    var natural: bool = await _natural_shore(game)
    print("PASS" if natural else "FAIL", " saída na margem natural")
    var exits: bool = await _shore(game)
    print("PASS" if exits else "FAIL", " sai da água e anda dois blocos na margem")
    root.get_node("Sfx").stop_playback()
    await create_timer(.15).timeout
    quit(int(not stays_in_water or not exits or not natural or not corner))
