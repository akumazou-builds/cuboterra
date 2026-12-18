extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

var passed := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, note: String) -> bool:
    print("PASS " if ok else "FAIL ", note)
    passed += int(ok)
    failed += int(not ok)
    return ok


func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("MONTARIA E ÁGUA %d/%d" % [passed, passed + failed])
    quit(int(failed > 0))



func _right_click() -> void:
    var button := InputEventMouseButton.new()
    button.button_index = MOUSE_BUTTON_RIGHT
    button.pressed = true
    root.push_input(button, true)
    var release := button.duplicate() as InputEventMouseButton
    release.pressed = false
    root.push_input(release, true)
    await physics_frame
    await physics_frame


func _w(on: bool) -> void:
    var key := InputEventKey.new()
    key.keycode = KEY_W
    key.physical_keycode = KEY_W
    key.pressed = on
    Input.parse_input_event(key)
    Input.flush_buffered_events()


func _course(world: Node3D, z0: int, water_margin: bool) -> void:
    for x in range(-3, 10):
        for z in range(z0 - 1, z0 + 2):
            for y in range(102, 108):
                world.set_block(x, y, z, Ids.AIR)
            world.set_block(x, 103, z, Ids.STONE)
            if x >= 4:
                world.set_block(x, 104, z, Ids.STONE)
            elif x >= 1 and water_margin:
                world.set_block(x, 104, z, Ids.WATER)


func _climb(game: Node3D, z: float, label: String, water_margin: bool, slabs := false, already_on_slab := false) -> void:
    var point := Vector3(2.5, 104.501, z) if already_on_slab else Vector3(-1.5, 104.001, z)
    _course(game.world, floori(z), water_margin)
    if slabs:
        for x in range(1, 4):
            for zcell in range(floori(z) - 1, floori(z) + 2):
                game.world.set_block(x, 104, zcell, Ids.SLAB)
    var mount: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, point, {"speed": 9})
    mount.set_physics_process(false)
    mount.equip_saddle()
    game.player.teleport(point + Vector3.LEFT * 1.3)
    game.player.rotation.y = -PI / 2.0
    await _right_click()
    if not _check(game.player.mount == mount, "clique direito monta para " + label):
        return
    _w(true)
    for frame in 125:
        game.player._physics_process(1.0 / 60.0)
        if mount.body.pos.x >= 7.5:
            break
    _w(false)
    _check(mount.body.pos.x >= 5.0 and mount.body.pos.y > 104.97 and mount.body.on_floor
        and game.player.mount == mount,
        "%s sem pular: X %.3f, Y %.3f" % [label, mount.body.pos.x, mount.body.pos.y])
    game.player.dismount()
    game.mobs.animals.erase(mount)
    mount.queue_free()


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var id: String = saves.create_world("QA cavalo", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if not _check(root.get_node("Game").start_world(id), "abre mundo de teste"):
        await _finish()
        return
    var end := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < end and (not is_instance_valid(current_scene) or current_scene.get("started") != true):
        await process_frame
    if not _check(is_instance_valid(current_scene) and current_scene.get("started") == true, "cena real pronta"):
        await _finish()
        return
    var game: Node3D = current_scene
    var world: Node3D = game.world
    var player: Node3D = game.player
    player.set_physics_process(false)
    world.set_process(false)
    for x in range(-3, 13):
        for z in range(-6, -1):
            for y in range(100, 106):
                world.set_block(x, y, z, Ids.AIR)
            if x < 5:
                world.set_block(x, 103, z, Ids.STONE)
                if x >= 1:
                    world.set_block(x, 104, z, Ids.WATER)
            else:
                world.set_block(x, 101, z, Ids.STONE)
                for y in range(102, 105):
                    world.set_block(x, y, z, Ids.WATER)
    var at := Vector3(-1.5, 104.001, -3.5)
    var horse: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, at, {"speed": 9, "jump": 2.5})
    horse.set_physics_process(false)
    player.teleport(at + Vector3.LEFT * 1.3)
    player.rotation.y = -PI / 2.0
    player.head.rotation.x = -.18
    game.inventory.slots[0] = Stack.new(Ids.SADDLE, 1)
    game.inventory.changed.emit()
    await _right_click()
    _check(horse.saddle and game.inventory.get_stack(0) == null and player.mount == null, "clique direito equipa e consome a sela")
    await _right_click()
    if not _check(player.mount == horse, "segundo clique direito monta em terra"):
        await _finish()
        return
    _w(true)
    var crossed_dry := false
    var shallow_ticks := 0
    var on_bottom := true
    var deepest := -INF
    var unmounted := false
    for step in 180:
        player._physics_process(1.0 / 60.0)
        var pt: Vector3 = horse.body.pos
        if pt.x >= -.5 and pt.x < 1.0:
            crossed_dry = true
        if pt.x >= 2.0 and pt.x < 4.5:
            shallow_ticks += 1
            on_bottom = on_bottom and absf(pt.y - 104.001) < .035 and horse.body.on_floor
        if is_instance_valid(player.mount):
            deepest = maxf(deepest, pt.x)
        else:
            unmounted = true
            break
    _w(false)
    _check(crossed_dry, "continua respondendo à rédea no trecho seco")
    _check(shallow_ticks >= 6 and on_bottom, "vadeia no piso sem flutuar (%d quadros)" % shallow_ticks)
    _check(unmounted and deepest < 5.3 and horse.rider == null, "água funda desmonta na entrada (última posição montada x=%.3f)" % deepest)
    if is_instance_valid(player.mount):
        player.dismount()
    _check(not player.body.overlaps(world, player.global_position), "desmontagem mantém o jogador fora de sólidos")
    horse.body.pos = Vector3(7.5, 104.94, -3.5)
    horse.global_position = horse.body.pos
    _check(not horse.start_ride(player), "não remonta no cavalo boiando no fundo")
    if is_instance_valid(player.mount):
        player.dismount()
    horse.body.pos = Vector3(3.5, 104.001, -3.5)
    horse.global_position = horse.body.pos
    _check(horse.start_ride(player), "permite montar em um bloco de água rasa")
    player.dismount()
    player.head.rotation.x = -.18
    await _climb(game, -8.5, "sobe degrau seco de um bloco", false)
    await _climb(game, -13.5, "sobe margem de água rasa", true)
    await _climb(game, -8.5, "sobe bloco inteiro a partir da laje", false, true)
    await _climb(game, -13.5, "sobe bloco já montado na laje", false, true, true)
    var saved_at := Vector3(-1.5, 104.001, -8.5)
    var legacy: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, saved_at, {"saddle": true, "speed": 0, "jump": -1})
    legacy.set_physics_process(false)
    _check(legacy.run_speed == 7.0 and legacy.jump_height == 1.6, "atributos inválidos restaurados com mínimos legítimos")
    player.teleport(saved_at + Vector3.LEFT * 1.3)
    player.rotation.y = -PI / 2.0
    await _right_click()
    _w(true)
    for frame in 22:
        player._physics_process(1.0 / 60.0)
    _w(false)
    _check(player.mount == legacy and legacy.body.pos.x > saved_at.x + 1.0, "cavalo selado restaurado com dado inválido responde a W")
    player.dismount()
    await _finish()
