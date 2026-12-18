extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(pass_check: bool, label: String) -> void:
    checks += 1
    failures += int(not pass_check)
    print("PASS " if pass_check else "FAIL ", label)

func _ticks(count: int) -> void:
    for i in count:
        await physics_frame

func _forward(pressed: bool) -> void:
    var ev := InputEventKey.new()
    ev.physical_keycode = KEY_W
    ev.pressed = pressed
    Input.parse_input_event(ev)
    Input.flush_buffered_events()

func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var sm := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var wid: String = sm.create_world("QA degrau", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if not session.start_world(wid):
        quit(2)
        return
    var deadline := Time.get_ticks_msec() + 25000
    while (not is_instance_valid(current_scene) or current_scene.scene_file_path != "res://scenes/game_world.tscn" or not current_scene.get("started")) and Time.get_ticks_msec() < deadline:
        await process_frame
    var game = current_scene
    if not game.get("started"):
        quit(2)
        return
    var player = game.player
    var world = game.world
    world.set_process(false)
    root.get_node("Settings").auto_jump = false
    for x in range(0, 7):
        for z in range(-8, -1):
            world.set_block(x, 103, z, Ids.STONE)
            world.set_block(x, 104, z, Ids.AIR)
            world.set_block(x, 105, z, Ids.AIR)
            world.set_block(x, 106, z, Ids.AIR)
    for x in range(1, 6):
        world.set_block(x, 104, -4, Ids.SLAB)
        world.set_block(x, 104, -5, Ids.STONE)
        world.set_block(x, 104, -6, Ids.STONE)
        world.set_block(x, 104, -7, Ids.STONE)
    _check(world.get_block(3, 104, -4) == Ids.SLAB and world.get_block(3, 104, -5) == Ids.STONE, "laje e bloco no mundo ativo")
    player.rotation.y = 0.0
    player.teleport(Vector3(3.5, 104.0, -2.5))
    await _ticks(4)
    _forward(true)
    await _ticks(63)
    _forward(false)
    var first: Vector3 = player.global_position
    _check(first.z < -4.6 and first.y >= 104.99, "chão → laje → bloco sem pulo: %s" % first)
    _check(first.y < 105.02, "transição não lança o jogador ao ar")
    for x in range(1, 6):
        world.set_block(x, 105, -5, Ids.STONE)
    player.teleport(Vector3(3.5, 104.51, -3.5))
    await _ticks(4)
    _forward(true)
    await _ticks(34)
    _forward(false)
    var wall: Vector3 = player.global_position
    _check(wall.z > -4.0 and wall.y < 104.53, "parede alta ainda bloqueia: %s" % wall)
    for x in range(1, 6):
        world.set_block(x, 105, -5, Ids.AIR)
        world.set_block(x, 106, -5, Ids.STONE)
    player.teleport(Vector3(3.5, 104.51, -3.5))
    await _ticks(4)
    _forward(true)
    await _ticks(34)
    _forward(false)
    var ceiling: Vector3 = player.global_position
    _check(ceiling.z > -4.0 and ceiling.y < 104.53, "teto baixo não pode ser atravessado: %s" % ceiling)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("LAJE %d/%d" % [checks - failures, checks])
    quit(int(failures > 0))
