extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

const BED_Y := 103
const SEED := 1557406479
var game: Node3D
var player: Node3D
var world: Node3D
var passed := 0
var failed := 0
var begin := 0


func _initialize() -> void:
    _run.call_deferred()


func _record(ok: bool, phase: String, detail := "") -> bool:
    print("%s +%.3fs seed=%d %s %s" % ["PASS" if ok else "FAIL", (Time.get_ticks_msec()-begin)/1000.0, SEED, phase, detail])
    passed += int(ok)
    failed += int(not ok)
    return ok


func _wait_until(check: Callable, seconds: float) -> bool:
    var end := Time.get_ticks_msec() + int(seconds * 1000)
    while Time.get_ticks_msec() < end:
        if check.call():
            return true
        await physics_frame
    return check.call()


func _key(code: Key, pressed: bool) -> void:
    var e := InputEventKey.new()
    e.physical_keycode = code
    e.keycode = code
    e.pressed = pressed
    Input.parse_input_event(e)
    Input.flush_buffered_events()


func _look_at(point: Vector3) -> void:
    var offset: Vector3 = point - player.eye_position()
    player.rotation.y = atan2(-offset.x,-offset.z)
    player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())


func _click() -> void:
    var click := InputEventMouseButton.new()
    click.button_index = MOUSE_BUTTON_RIGHT
    click.pressed = true
    root.push_input(click, true)
    var release := click.duplicate() as InputEventMouseButton
    release.pressed = false
    root.push_input(release, true)
    await physics_frame
    await physics_frame


func _build_fixture() -> void:
    for x: int in range(-11, 17):
        for z: int in range(-13, 6):
            for y: int in range(102, 108):
                world.set_block(x,y,z,Ids.AIR)
            world.set_block(x, BED_Y, z, Ids.STONE)
            if z <= -8 and x in [0, 1, 2]:
                world.set_block(x,104,z,Ids.SLAB)
            if z <= -8 and x in [3, 4, 5]:
                world.set_block(x,104,z,Ids.STONE)
            if z >= -6 and z <= -2 and x >= -5 and x <= 11:
                world.set_block(x,104,z,Ids.WATER)
            if (z >= -6 and z <= -2 and (x >= 12 or x == -6)) or (z in [-7,-1] and x >= -6 and x <= 12):
                world.set_block(x,104,z,Ids.STONE)
    print("FIXTURE y103 floor, horse z-10.5 slab x0..2 and ledge x3..5, boat z-3.5 water x-5..11, rail z2 x-8..9")


func _horse() -> void:
    var point := Vector3(-3.5,104.001,-10.5)
    var horse: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE,point,{"speed":9,"jump":2.5,"persistent":true})
    horse.set_physics_process(false)
    player.teleport(point + Vector3.LEFT * 1.6)
    _look_at(point+Vector3.UP*1.15)
    game.inventory.slots[0] = Stack.new(Ids.SADDLE,1)
    game.inventory.changed.emit()
    await _click()
    if not _record(horse.saddle and game.inventory.slots[0] == null, "sela com clique", str(player.position)):
        return
    await _click()
    if not _record(player.mount == horse, "monta com clique", str(player.position)):
        return
    _key(KEY_W,true)
    var crossed := await _wait_until(func() -> bool: return horse.global_position.x >= 6.4, 6)
    _key(KEY_W,false)
    _record(crossed,"cavalo: atravessou limite x0 + laje e bloco",str(horse.position))
    _key(KEY_S,true)
    var back := await _wait_until(func() -> bool: return horse.global_position.x < -2.5, 6)
    _key(KEY_S,false)
    _record(back,"cavalo: voltou pela mesma trilha",str(horse.position))
    _key(KEY_SHIFT,true)
    _key(KEY_SHIFT,false)
    _record(player.mount == null,"cavalo: desmontagem por Shift",str(player.position))


func _boat() -> void:
    var point := Vector3(-4.5,104.82,-3.5)
    var boat: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.BOAT,point,{"persistent":true,"heading":-PI/2.0})
    player.teleport(Vector3(-5.65,104.001,-3.5))
    _look_at(point+Vector3.UP*.28)
    await _click()
    if not _record(player.mount == boat,"barco: embarca mirando no casco",str(player.position)):
        return
    _key(KEY_A,true)
    _key(KEY_D,true)
    var crossed := await _wait_until(func() -> bool: return boat.global_position.x >= 10.0, 9)
    _key(KEY_A,false)
    _key(KEY_D,false)
    _record(crossed and boat.global_position.y >= 104.56,"barco: cruza limite + não afunda",str(boat.position))
    _key(KEY_SHIFT,true)
    _key(KEY_SHIFT,false)
    _look_at(Vector3(15.5,player.eye_position().y,-3.5))
    _key(KEY_W,true)
    _key(KEY_SPACE,true)
    var dry := await _wait_until(func() -> bool: return player.position.x > 12.75 and not player.in_water, 7)
    _key(KEY_W,false)
    _key(KEY_SPACE,false)
    _record(player.mount == null and dry,"barco: desembarca e chega ao piso seco",str(player.position))


func _boat_low_roof() -> void:
    for x in range(0, 4):
        for z in range(-6, -1):
            world.set_block(x,106,z,Ids.STONE)
    var point := Vector3(-4.5,104.82,-3.5)
    var boat: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.BOAT,point,{"persistent":true,"heading":-PI/2.0})
    player.teleport(Vector3(-5.65,105.001,-3.5))
    _look_at(point+Vector3.UP*.28)
    await _click()
    if not _record(player.mount == boat,"sonda teto: embarca",str(player.position)):
        return
    _key(KEY_A,true)
    _key(KEY_D,true)
    var clip := await _wait_until(func() -> bool: return player.body.overlaps(world,player.position),4)
    _key(KEY_A,false)
    _key(KEY_D,false)
    _record(not clip,"sonda teto: jogador não deve entrar no teto sólido",
        "hull=%s player=%s block=roof x0..3 y106 z-6..-2" % [str(boat.position),str(player.position)])
    _key(KEY_SHIFT,true)
    _key(KEY_SHIFT,false)


func _horse_loaded_roof(id: String) -> void:
    for x in range(0,4):
        for z in range(-6,-1):
            world.set_block(x,107,z,Ids.STONE)
    var point := Vector3(-4.5,104.82,-3.5)
    var boat: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.BOAT,point,{"persistent":true,"heading":-PI/2.0})
    var horse: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE,point+Vector3(.1,0,.72),{"persistent":true,"saddle":true,"cargo":[[Ids.COBBLE,7,0,0]]})
    horse.set_physics_process(false)
    if not _record(boat.try_board_passenger(horse),"sonda teto y107: cavalo maior entra no casco", "altura=%.2f" % horse.body.height):
        return
    player.teleport(Vector3(-2.75,105.001,-3.5))
    _look_at(point+Vector3.UP*.28)
    await _click()
    if not _record(player.mount == boat,"sonda teto: jogador embarca",str(player.position)):
        return
    player.rotation.y = -PI / 2.0
    _record(not player.body.overlaps(world,Vector3(1.5,105.1375,-3.5)) and horse.body.overlaps(world,Vector3(1.5,105.1575,-3.5)),
        "fixture distingue teto permitido para jogador de teto obstruindo cavalo")
    _key(KEY_A,true)
    _key(KEY_D,true)
    var until := Time.get_ticks_msec()+2100
    var tidy := true
    var ejected := false
    while Time.get_ticks_msec()<until:
        tidy = tidy and not player.body.overlaps(world,player.position) and not horse.body.overlaps(world,horse.position)
        ejected = ejected or not is_instance_valid(boat.boat_passenger)
        if ejected and boat.position.x>2.0:
            break
        await physics_frame
    _key(KEY_A,false)
    _key(KEY_D,false)
    _record(tidy,"sem clip em ambos durante travessia","casco=%s cavalo=%s saiu=%s" % [str(boat.position),str(horse.position),str(ejected)])
    _record(horse.saddle and horse.cargo[0].id==Ids.COBBLE and horse.cargo[0].count==7,"continua com sela e sete itens")
    _key(KEY_SHIFT,true)
    _key(KEY_SHIFT,false)
    if not _record(game.save_game(),"salva em fronteira do chunk",id):
        return
    var session := root.get_node("Game")
    session.return_to_menu()
    await scene_changed
    if not session.start_world(id) or not await _wait_until(func() -> bool: return is_instance_valid(current_scene) and current_scene.get("started")==true,8):
        _record(false,"reabre mesma cena")
        return
    game=current_scene
    var loaded := await _wait_until(func() -> bool:
        for actor in game.mobs.animals:
            if actor.kind==actor.Kind.HORSE and actor.saddle:
                return true
        return false,6)
    if not _record(loaded,"reabre com cavalo selado"):
        return
    var num := 0
    var goods := 0
    for actor in game.mobs.animals:
        if actor.kind==actor.Kind.HORSE and actor.saddle:
            num+=1
            if actor.cargo[0]!=null and actor.cargo[0].id==Ids.COBBLE:
                goods+=actor.cargo[0].count
    _record(num==1 and goods==7,"sete itens em um único cavalo, sem duplicar","cavalos=%d itens=%d" % [num,goods])


func _cart() -> void:
    var rails: Node3D = game.railway
    var count := 0
    for x: int in range(-8,10):
        count += int(rails.place_rail(Vector3i(x,104,2),Vector3.RIGHT))
    var setup: bool = rails.place_cart(Vector3i(-7,104,2),Vector3.RIGHT)
    if not _record(count == 18 and setup,"trilho: fixture x -8..9",str(count)):
        return
    var cart: Node3D = rails._carts[0]
    player.teleport(Vector3(-7.8,104.001,2.5))
    _look_at(cart.global_position+Vector3.UP*.34)
    await _click()
    if not _record(player.mount == cart,"trilho: entra por clique",str(player.position)):
        return
    _key(KEY_W,true)
    var forward := await _wait_until(func() -> bool: return cart.global_position.x > 7.0, 10)
    _key(KEY_W,false)
    _record(forward,"trilho: atravessa chunk leste",str(cart.position))
    _key(KEY_S,true)
    var backward := await _wait_until(func() -> bool: return cart.global_position.x < -5.0, 10)
    _key(KEY_S,false)
    _record(backward,"trilho: retorno a oeste sem descarrilar",str(cart.position))
    _key(KEY_SHIFT,true)
    _key(KEY_SHIFT,false)
    _record(player.mount == null,"trilho: desmonta por Shift",str(player.position))


func _reopen(id: String) -> void:
    var session := root.get_node("Game")
    var where: Vector3 = player.position
    session.return_to_menu()
    await scene_changed
    if not _record(session.start_world(id), "reabre mesmo mundo", id):
        return
    if not _record(await _wait_until(func() -> bool: return is_instance_valid(current_scene) and current_scene.get("started") == true,30),
            "mundo reabre sem bloqueio"):
        return
    game = current_scene
    player = game.player
    world = game.world
    _record(player.position.distance_squared_to(where) < .7 and player.mount == null and not player.body.overlaps(world,player.position),"posição volta, fora dos sólidos",str(player.position))
    _record(game.railway._tracks.size() == 18 and game.railway._carts.size() == 1,"trilho e carrinho sem duplicação", "%d/%d" % [game.railway._tracks.size(),game.railway._carts.size()])
    var persisted := await _wait_until(func() -> bool:
        var horses := 0
        var boats := 0
        for animal in game.mobs.animals:
            if is_instance_valid(animal) and animal.kind == animal.Kind.HORSE and animal.saddle:
                horses += 1
            elif is_instance_valid(animal) and animal.kind == animal.Kind.BOAT and animal.persistent:
                boats += 1
        return horses == 1 and boats == 1, 4)
    _record(persisted,"cavalo selado e barco retornam")
    if game.railway._carts.size() == 1:
        var cart: Node3D = game.railway._carts[0]
        _look_at(cart.position + Vector3.UP*.34)
        await _click()
        _record(player.mount == cart,"trilho: remonta após reabrir",str(cart.position))


func _run() -> void:
    begin = Time.get_ticks_msec()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.size = Vector2i(1280,720)
    var save: Node = root.get_node("SaveManager")
    var id: String = save.create_world("Maratona transporte",SEED,Ids.MODE_SURVIVAL,0,4)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    if not await _wait_until(func() -> bool: return is_instance_valid(current_scene) and current_scene.get("started") == true,30):
        quit(2)
        return
    game = current_scene
    player = game.player
    world = game.world
    _build_fixture()
    if "--roof-probe" in OS.get_cmdline_user_args():
        await _boat_low_roof()
        root.get_node("Sfx").stop_playback()
        await create_timer(.25).timeout
        quit(int(failed > 0))
        return
    if "--horse-roof-probe" in OS.get_cmdline_user_args():
        await _horse_loaded_roof(id)
        root.get_node("Sfx").stop_playback()
        await create_timer(.25).timeout
        print("HORSE ROOF %d/%d" % [passed, passed+failed])
        quit(int(failed > 0))
        return
    await _horse()
    if is_instance_valid(player.mount):
        player.dismount()
    await _boat()
    if is_instance_valid(player.mount):
        player.dismount()
    await _cart()
    if _record(game.save_game(),"persiste mundo de teste",id):
        await _reopen(id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("TRANSPORT ROUTE %d/%d real_seconds=%.2f" % [passed, passed+failed,(Time.get_ticks_msec()-begin)/1000.0])
    quit(int(failed > 0))
