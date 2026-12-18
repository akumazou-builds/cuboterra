extends SceneTree
## Exercita barco e jogador reais em água profunda e perfil descartável.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const CENTER := Vector3(0.5, 93.0, -3.5)
const SURFACE := 94.9375
const WATERLINE := SURFACE - 0.12
const DT := 1.0 / 60.0
var world: Node3D
var player: Node3D
var game: Node3D
var boat: Node3D
var checks := 0
var failed := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    checks += 1
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", label)
    return ok


func _world_ready() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" \
        and bool(current_scene.get("started"))


func _reset_boat(point: Vector3 = Vector3(CENTER.x, WATERLINE, CENTER.z)) -> void:
    boat.body.pos = point
    boat.global_position = point
    boat.rotation.y = 0.0
    boat._yaw_speed = 0.0
    boat._velocity = Vector3.ZERO


func _ride(keys: Array[String], frames: int) -> void:
    for key in keys:
        Input.action_press(key)
    for frame in range(frames):
        boat.ride_step(player, DT)
    for key in keys:
        Input.action_release(key)


func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.24).timeout
    print("BARCO %d/%d" % [checks - failed, checks])
    quit(int(failed != 0))


func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var world_id: String = saves.create_world("QA barco", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not _check(root.get_node("Game").start_world(world_id), "cria mundo"):
        await _finish()
        return
    var deadline := Time.get_ticks_msec() + 30000
    while not _world_ready() and Time.get_ticks_msec() < deadline:
        await process_frame
    if not _check(_world_ready(), "cena de jogo real carregou"):
        await _finish()
        return
    game = current_scene
    world = game.world
    player = game.player
    player.set_physics_process(false)
    for x in range(-6, 7):
        for z in range(-13, 6):
            for y in range(90, 95):
                world.set_block(x, y, z, Ids.WATER)
    world.set_process(false)
    player.teleport(CENTER + Vector3(0, -1.62, 2.0))
    player.rotation.y = 0.0
    player.head.rotation.x = 0.0
    game.interaction.target = {}
    game.inventory.slots[0] = Stack.new(Ids.BOAT, 1)
    game.interaction.select(0)
    _check(game.interaction._use_vehicle_or_animal(game.inventory.slots[0]),
        "interação de jogo coloca barco mirando água abaixo da superfície")
    for actor: Node3D in game.mobs.animals:
        if actor.kind == actor.Kind.BOAT:
            boat = actor
    if not _check(is_instance_valid(boat), "barco encontrado após usar o item"):
        await _finish()
        return
    boat.set_physics_process(false)
    _check(absf(boat.position.y - WATERLINE) < .025, "barco já nasce na linha d'água, não onde o raio submerso bateu")
    _reset_boat(CENTER)
    for frame in range(180):
        boat._physics_process(DT)
    _check(absf(boat.position.y - WATERLINE) < .025 and absf(boat._velocity.y) < .03,
        "barco vazio sobe do fundo e se estabiliza")
    player.input_enabled = true
    _check(boat.start_ride(player), "jogador monta com sucesso")
    _reset_boat()
    var start: Vector3 = boat.position
    _ride(["move_forward"], 100)
    _ride(["move_back"], 100)
    _check(boat.position.distance_to(start) < .03, "W e S não remam nem giram")
    _check(player.position.y > SURFACE and player.body.pos.is_equal_approx(player.global_position),
        "com jogador montado e parado, corpo acompanha o assento acima da água")
    _reset_boat()
    _ride(["move_left"], 76)
    _check(boat.position.x < CENTER.x - .3 and boat.rotation.y > .7 and absf(boat.position.y - WATERLINE) < .03,
        "A sozinho rema e vira à esquerda, sem afundar")
    _reset_boat()
    _ride(["move_right"], 76)
    _check(boat.position.x > CENTER.x + .3 and boat.rotation.y < -.7 and absf(boat.position.y - WATERLINE) < .03,
        "D sozinho rema e vira à direita, sem afundar")
    _reset_boat()
    _ride(["move_left", "move_right"], 75)
    _check(boat.position.z < CENTER.z - 5.0 and absf(boat.position.x - CENTER.x) < .03
        and absf(boat.rotation.y) < .02 and absf(boat.position.y - WATERLINE) < .03,
        "A + D avança reto e mantém a flutuação")
    _reset_boat()
    _ride(["move_left"], 40)
    var turning_yaw: float = boat.rotation.y
    _ride(["move_left", "move_right"], 30)
    _check(absf(boat.rotation.y - turning_yaw) < .15,
        "acionar os dois remos corta a guinada residual ao fim da curva")
    _reset_boat()
    _ride(["move_left", "move_right"], 48)
    var release_point: Vector3 = boat.position
    _ride([], 48)
    _check(boat.position.distance_to(release_point) < 1.65,
        "soltar os remos segura a deriva na aproximação da margem")
    player.dismount()
    _check(not is_instance_valid(boat.rider) and not is_instance_valid(player.mount), "sair da montaria limpa os dois lados")
    await _finish()
