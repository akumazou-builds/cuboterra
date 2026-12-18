extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const ROW := [Vector3i(2,104,-4), Vector3i(1,104,-4), Vector3i(0,104,-4), Vector3i(-1,105,-4), Vector3i(-2,105,-4), Vector3i(-3,105,-4)]
var game: Node3D
var checks := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    checks += 1
    failed += int(not ok)
    return ok

func _ready_world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.get("started"))

func _wait() -> bool:
    var deadline := Time.get_ticks_msec() + 30000
    while not _ready_world() and Time.get_ticks_msec() < deadline:
        await process_frame
    return _ready_world()

func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("RAMPA %d/%d" % [checks - failed, checks])
    quit(int(failed > 0))

func _aim(at: Vector3, point: Vector3) -> void:
    var player: Node3D = game.player
    player.teleport(at)
    var offset: Vector3 = point - player.eye_position()
    player.rotation.y = atan2(-offset.x, -offset.z)
    player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())

func _item(id: int) -> void:
    game.inventory.slots[0] = null if id == Ids.AIR else Stack.new(id, 4)
    game.interaction.select(0)
    game.inventory.changed.emit()

func _click() -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_RIGHT
    event.pressed = true
    root.push_input(event, true)
    var release := event.duplicate() as InputEventMouseButton
    release.pressed = false
    root.push_input(release, true)
    await physics_frame
    await physics_frame

func _drive(cart: Node3D, code: Key, frames: int) -> bool:
    var event := InputEventKey.new()
    event.physical_keycode = code
    event.keycode = code
    event.pressed = true
    Input.parse_input_event(event)
    Input.flush_buffered_events()
    var clear := true
    for i in frames:
        game.player._physics_process(1.0 / 60.0)
        clear = clear and not game.player.body.overlaps(game.world, game.player.global_position)
    var release := event.duplicate() as InputEventKey
    release.pressed = false
    Input.parse_input_event(release)
    Input.flush_buffered_events()
    return clear

func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not dir.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(dir + "/"):
        quit(2)
        return
    root.size = Vector2i(1280, 720)
    var saves := root.get_node("SaveManager")
    var session := root.get_node("Game")
    var id: String = saves.create_world("QA rampa", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not _check(session.start_world(id) and await _wait(), "cena real iniciada"):
        await _finish()
        return
    game = current_scene
    var world: Node3D = game.world
    var railway: Node3D = game.railway
    game.player.set_physics_process(false)
    world.set_process(false)
    for x in range(-5, 5):
        for z in range(-5, -2):
            for y in range(104, 110):
                world.set_block(x, y, z, Ids.AIR)
            world.set_block(x, 103, z, Ids.STONE)
            if x < 0:
                world.set_block(x, 104, z, Ids.STONE)

    for i in ROW.size():
        var at: Vector3i = ROW[i]
        _item(Ids.POWERED_TRACK if i == 2 else Ids.MINE_TRACK)
        if i == 2:
            # Clica no lado do degrau, onde há apoio de piso à frente.
            _aim(Vector3(2.8, 104, -3.5), Vector3(.0,104.45,-3.5))
        else:
            _aim(Vector3(at) + Vector3(1.4,0,.5), Vector3(at) + Vector3(.5, -.08, .5))
        await _click()
        _check(railway.usable(at), "clique real coloca trilho %s" % str(at))
    var ramp: Vector3i = ROW[2]
    if not _check(railway.rise_dir(ramp) == Vector3i.LEFT, "rampa aponta para o trilho 1 bloco acima no chunk vizinho"):
        await _finish()
        return
    _check(railway._views[ramp].mesh.get_aabb().size.y > 1.0 and railway._powered.has(ramp),
        "malha do trilho energizado inclina até a face superior")
    var wire := ramp + Vector3i.FORWARD
    var battery := wire + Vector3i.RIGHT
    for part: Vector3i in [wire, battery]:
        world.set_block(part.x, part.y, part.z, Ids.ENERGY_MODULE)
    game.energy.cycle(battery)
    game.energy.cycle(battery)
    game.energy.add_alchemical_charge(battery, 12)
    await process_frame
    await process_frame
    _check(game.energy.available_at(wire) == 12, "circuito real liga à rampa")
    _check(not railway.place_rail(ramp + Vector3i.BACK, Vector3.BACK), "rampa não aceita bifurcação")

    var low: Vector3i = ROW[0]
    _item(Ids.MINECART)
    _aim(Vector3(4.3,104,-3.5), Vector3(low) + Vector3(.5,.095,.5))
    await _click()
    var cart: Node3D = railway._carts.front() if not railway._carts.is_empty() else null
    if not _check(is_instance_valid(cart), "coloca carrinho no trilho por clique"):
        await _finish()
        return
    _aim(Vector3(4.4,104,-3.5), cart.global_position + Vector3.UP * .36)
    await _click()
    if not _check(game.player.mount == cart, "clique direito mirando carrinho monta mesmo com kit na mão"):
        await _finish()
        return
    world.set_block(-1, 106, -4, Ids.STONE)
    var no_clip := _drive(cart, KEY_W, 100)
    _check(no_clip and cart.cell.x >= 0 and cart.speed < .05, "rampa com teto baixo para antes de prensar o cavaleiro")
    world.set_block(-1, 106, -4, Ids.AIR)
    no_clip = _drive(cart, KEY_W, 140)
    var reached_top: bool = no_clip and cart.cell == ROW.back() and cart.global_position.y > 105.0
    _check(reached_top, "W sobe rampa e chega ao fim sem atravessar sólidos: %s" % str(cart.global_position))
    _check(game.energy.charge_at(battery) == 10, "passagem da subida debita um impulso mesmo após a parada por teto")
    var stopped_at: Vector3 = cart.global_position
    _drive(cart, KEY_W, 45)
    _check(cart.global_position == stopped_at, "W contínuo para na ponta sem inverter sozinho")
    no_clip = _drive(cart, KEY_S, 145)
    _check(reached_top and no_clip and cart.cell == ROW.front() and cart.global_position.y < 104.3, "S volta da ponta de cima até o início sem atravessar sólidos")
    game.player.dismount()
    _aim(Vector3(4.4,104,-3.5), cart.global_position + Vector3.UP * .36)
    await _click()
    no_clip = _drive(cart, KEY_W, 145)
    _check(game.player.mount == cart and no_clip and cart.cell == ROW.back(), "remonta na ponta com orientação anterior para fora; W encontra o único trilho disponível")
    game.player.dismount()
    _check(game.save_game(), "salva trilhos e carrinho")
    session.return_to_menu()
    await scene_changed
    _check(session.start_world(id) and await _wait(), "reabre mundo com rampa")
    railway = current_scene.railway
    _check(railway._tracks.size() == ROW.size() and railway.rise_dir(ramp) == Vector3i.LEFT
        and railway._powered.has(ramp) and railway._carts.size() == 1 and railway._carts[0].cell == ROW.back(), "reabertura mantém rampa e posição do carrinho")
    await _finish()
