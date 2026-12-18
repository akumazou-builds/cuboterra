extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")

var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _loaded() -> Node:
    var until := Time.get_ticks_msec() + 30000
    while Time.get_ticks_msec() < until:
        if is_instance_valid(current_scene) and current_scene.get("started") == true:
            return current_scene
        await process_frame
    return null


func _submit(game: Node, text: String) -> void:
    game.chat.open(text)
    game.chat.input.text_submitted.emit(game.chat.input.text)
    print("CHAT ", game.chat._entries.back())


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    var id: String = saves.create_world("QA ride", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if id.is_empty() or not manager.start_world(id):
        quit(2)
        return
    var game := await _loaded()
    if game == null:
        quit(2)
        return
    var player: Node3D = game.player
    var world: Node3D = game.world
    var origin := Vector3i(player.position.floor())
    origin.y = 104
    for x in range(-5, 22):
        for z in range(-5, 6):
            world.set_block(origin.x + x, origin.y - 1, origin.z + z, Ids.STONE)
    var start := Vector3(origin) + Vector3(0.5, 0.001, 0.5)
    player.teleport(start)
    var horse: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.HORSE, start + Vector3.RIGHT * 2.0)
    horse.set_physics_process(false)
    var boat: Node3D = game.mobs.spawn_animal(game.mobs.Animal.Kind.BOAT, start + Vector3.FORWARD * 2.0)
    boat.set_physics_process(false)
    var horse_cmd := "/ride @s mount @e[type=horse,sort=nearest,limit=1]"
    var boat_cmd := "/ride @s mount @e[type=boat,sort=nearest,limit=1]"
    var leave_cmd := "/ride @s dismount"

    _submit(game, horse_cmd)
    _check(player.mount == null and horse.rider == null, "cavalo sem sela não é montado")
    horse.equip_saddle()
    horse.cargo[0] = Stack.new(Ids.ARMOR_FIRST, 1, 17, 2)
    game.inventory.slots[9] = Stack.new(Ids.STONE, 7)
    player.teleport(start + Vector3.RIGHT * 14.0)
    _submit(game, horse_cmd)
    _check(player.mount == null and horse.rider == null, "cavalo distante não é montado")
    player.teleport(start)
    var wall := origin + Vector3i.RIGHT
    world.set_block(wall.x, wall.y, wall.z, Ids.STONE)
    world.set_block(wall.x, wall.y + 1, wall.z, Ids.STONE)
    _submit(game, horse_cmd)
    _check(player.mount == null and horse.rider == null, "parede impede montar sem linha de visão")
    world.set_block(wall.x, wall.y, wall.z, Ids.AIR)
    world.set_block(wall.x, wall.y + 1, wall.z, Ids.AIR)

    _submit(game, horse_cmd)
    if player.mount != horse or horse.rider != player:
        _check(false, "chat monta o cavalo selado e mantém vínculo nos dois sentidos")
        quit(1)
        return
    _check(true, "chat monta o cavalo selado e mantém vínculo nos dois sentidos")
    await physics_frame
    await physics_frame
    _submit(game, boat_cmd)
    _check(player.mount == horse and horse.rider == player and boat.rider == null, "segunda montaria não altera nenhum dono")

    for x in range(-3, 4):
        for z in range(-3, 4):
            if x == 0 and z == 0:
                continue
            for y in range(0, 4):
                world.set_block(origin.x + 2 + x, origin.y + y, origin.z + z, Ids.STONE)
    _submit(game, leave_cmd)
    _check(player.mount == horse and horse.rider == player, "desmontagem bloqueada preserva assento e proprietário")
    for x in range(-3, 4):
        for z in range(-3, 4):
            if x == 0 and z == 0:
                continue
            for y in range(0, 4):
                world.set_block(origin.x + 2 + x, origin.y + y, origin.z + z, Ids.AIR)
    _submit(game, leave_cmd)
    _check(player.mount == null and horse.rider == null and not player.body.overlaps(world, player.position), "desmontagem livre limpa vínculo e evita sólidos")

    player.teleport(start)
    _submit(game, boat_cmd)
    _check(player.mount == boat and boat.rider == player, "chat monta barco real")
    _submit(game, leave_cmd)
    _check(player.mount == null and boat.rider == null, "desmontagem limpa vínculo do barco")
    player.teleport(start)
    var rail_cell := origin + Vector3i.BACK * 2
    if game.railway.place_rail(rail_cell, Vector3.FORWARD) and game.railway.place_cart(rail_cell, Vector3.FORWARD):
        var cart: Node3D = game.railway._carts.back()
        _submit(game, "/ride @s mount @e[type=minecart,limit=1,sort=nearest]")
        _check(player.mount == cart and cart.rider == player, "chat monta carrinho em trilho real")
        _submit(game, leave_cmd)
        _check(player.mount == null and cart.rider == null, "desmontagem limpa vínculo do carrinho")
    else:
        _check(false, "montagem da pista descartável")
    player.teleport(start)
    _check(game.save_game(), "salvamento manual")
    if not manager.start_world(id):
        quit(2)
        return
    await scene_changed
    game = await _loaded()
    if game == null:
        quit(2)
        return
    var restored: Node3D
    var until := Time.get_ticks_msec() + 8000
    while Time.get_ticks_msec() < until and not is_instance_valid(restored):
        for animal in game.mobs.animals:
            if animal.kind == game.mobs.Animal.Kind.HORSE and animal.saddle and animal.cargo[0] != null:
                restored = animal
                break
        await physics_frame
    _check(is_instance_valid(restored) and restored._visual.has_node("Sela") and restored.rider == null
        and restored.cargo[0].id == Ids.ARMOR_FIRST and restored.cargo[0].durability == 17
        and restored.cargo[0].protection == 2 and game.player.mount == null, "reabre sem vínculo obsoleto, com sela e carga intactas")
    _check(game.inventory.slots[9] != null and game.inventory.slots[9].id == Ids.STONE
        and game.inventory.slots[9].count == 7, "mochila pessoal permanece intacta na reabertura")
    root.get_node("Sfx").stop_playback()
    quit(int(failures > 0))
