extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const TRACK := [Vector3i(2,104,-4), Vector3i(1,104,-4), Vector3i(0,104,-4),
    Vector3i(-1,104,-4), Vector3i(-1,104,-3), Vector3i(-1,104,-2), Vector3i(-1,104,-1)]
var game: Node3D
var passed := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    passed += int(ok)
    failed += int(not ok)
    return ok

func _ready_world() -> bool:
    return (is_instance_valid(current_scene)
        and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.get("started")))

func _wait(test: Callable, ms: int) -> bool:
    var end := Time.get_ticks_msec() + ms
    while not test.call() and Time.get_ticks_msec() < end:
        await process_frame
    return test.call()

func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("TRANSPORTE SOLO: %d/%d" % [passed, passed + failed])
    quit(int(failed > 0))

func _aim(at: Vector3, point: Vector3) -> void:
    var player: Node3D = game.player
    player.teleport(at)
    var offset: Vector3 = point - player.eye_position()
    player.rotation.y = atan2(-offset.x, -offset.z)
    player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())

func _use(id: int, target: Dictionary) -> void:
    game.inventory.slots[0] = null if id == Ids.AIR else Stack.new(id, 1)
    game.interaction.select(0)
    game.interaction.target = target
    game.interaction._use_pending = true
    game.interaction._handle_use(0.0)

func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var world_id: String = saves.create_world("QA transporte", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not _check(session.start_world(world_id), "iniciar mundo"):
        await _finish()
        return
    if not _check(await _wait(_ready_world, 30000), "carregou cena Criativo solo"):
        await _finish()
        return
    game = current_scene
    var world: Node3D = game.world
    var railway: Node3D = game.railway
    if not _check(is_instance_valid(railway) and world.is_simulation_active(0,-4), "sistema de trilho ligado ao mundo real"):
        await _finish()
        return
    game.player.set_physics_process(false)
    world.set_process(false)
    for x in range(-3, 8):
        for z in range(-7, 1):
            world.set_block(x, 103, z, Ids.PLANKS)
            world.set_block(x, 104, z, Ids.AIR)
    _aim(Vector3(4.2,104,-3.5), Vector3(TRACK[0]) + Vector3(.5, .04, .5))
    for cell: Vector3i in TRACK:
        _use(Ids.MINE_TRACK, {"pos": cell + Vector3i.DOWN, "normal": Vector3i.UP, "dist": 4.8})
    var placed := true
    for cell: Vector3i in TRACK:
        placed = placed and railway.usable(cell) and world.get_block(cell.x, cell.y, cell.z) == Ids.AIR
    _check(placed and railway._views.size() == TRACK.size(), "sete trilhos e curva na cena, sem novos bytes no terreno")
    _check(not railway.place_rail(Vector3i(-2,104,-4), Vector3.LEFT), "entroncamento não suportado é recusado")
    _use(Ids.MINECART, {"pos": TRACK[0] + Vector3i.DOWN, "normal": Vector3i.UP, "dist": 4.8})
    var cart: Node3D = railway._carts.front() if not railway._carts.is_empty() else null
    if not _check(is_instance_valid(cart), "usar item mirando trilho coloca carrinho"):
        await _finish()
        return
    _aim(Vector3(4.2,104,-3.5), cart.global_position + Vector3.UP * .32)
    _use(Ids.AIR, {"dist": 4.8})
    _check(game.player.mount == cart, "clique direito embarca no carrinho")
    var overhead: Vector3i = TRACK[1] + Vector3i.UP
    world.set_block(overhead.x, overhead.y, overhead.z, Ids.STONE)
    Input.action_press("move_forward")
    for frame in range(68):
        cart.ride_step(game.player, 1.0 / 60.0)
    Input.action_release("move_forward")
    _check(cart.cell == TRACK[0] and cart.speed <= .02
        and not game.player.body.overlaps(world, game.player.body.pos),
        "carrinho ocupado não atravessa um teto baixo")
    world.set_block(overhead.x, overhead.y, overhead.z, Ids.AIR)
    Input.action_press("move_forward")
    for i in range(160):
        cart.ride_step(game.player, 1.0/60.0)
    Input.action_release("move_forward")
    _check(cart.cell == TRACK.back() and cart.speed <= .02 and game.player.mount == cart,
        "percorre curva entre chunks e para no fim sem descarrilar")
    game.player.dismount()
    _check(game.player.mount == null and cart.rider == null, "saída libera o assento")
    railway.push(cart.global_position + Vector3.BACK * .6, Vector3.FORWARD)
    _check(cart.speed > .1, "empurrão na direção do trilho movimenta carrinho vazio")

    var position := Vector3(6.5, 110, -3.5)
    for x in range(4, 10):
        for z in range(-6, -1):
            world.set_block(x, 109, z, Ids.STONE)
            world.set_block(x, 110, z, Ids.WATER)
    var boat: Node3D = game.mobs.spawn_animal(10, position + Vector3.UP * .8, {"persistent":true})
    var sheep: Node3D = game.mobs.spawn_animal(0, position + Vector3(1.22, .62, 0))
    boat.set_physics_process(false)
    sheep.set_physics_process(false)
    for step in range(10):
        game.mobs.push_boats(Vector3(8.58, 110.62, -3.5), Vector3.LEFT)
    _check(boat.boat_passenger == sheep and not sheep.is_physics_processing(),
        "empurrar ovelha até o casco ocupa uma vaga")
    _check(boat.start_ride(game.player) and boat.boat_passenger == sheep, "passageiro não ocupa a vaga do jogador")
    game.player.dismount()
    _check(game.save_game(), "salva trilhos, carrinho, casco e passageiro")
    var record: Dictionary = saves.load_entities(world_id)
    _check(record.railway_v1.rails.size() == 7 and record.railway_v1.carts.size() == 1,
        "registros aditivos no disco")
    session.return_to_menu()
    await scene_changed
    _check(session.start_world(world_id), "reabre o mesmo mundo")
    if not _check(await _wait(_ready_world, 30000), "cena restaurada"):
        await _finish()
        return
    game = current_scene
    _check(game.railway._tracks.size() == 7 and game.railway._carts.size() == 1
        and game.railway._carts[0].cell == TRACK.back() and game.railway._carts[0].rider == null,
        "reabertura preserva trilhos e carrinho, sem duplicar nem montar")
    _check(await _wait(func() -> bool:
        for actor: Node3D in game.mobs.animals:
            if actor.kind == actor.Kind.BOAT and is_instance_valid(actor.boat_passenger):
                return true
        return false, 4500), "passageiro reaparece no casco após reabrir")
    await _finish()
