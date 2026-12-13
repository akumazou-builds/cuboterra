extends SceneTree
## Exercita a colocação em mundo descartável sem acesso aos mundos do jogador.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
var failures := 0

func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ", title)
    failures += int(not ok)


func run() -> void:
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "121126"
    current_scene._on_create_confirm()
    await scene_changed
    var game = current_scene
    while not game.started:
        await physics_frame
    var w = game.world
    var action = game.interaction
    game.set_command_mode(true)
    var origin := Vector3i(floori(game.player.position.x),112,floori(game.player.position.z))
    w.set_block(origin.x,111,origin.z,Ids.STONE)
    game.player.teleport(Vector3(origin) + Vector3(0.5,0.01,0.5))
    for id in range(Ids.PLASTER, Ids.BENCH + 1):
        var i := id - Ids.PLASTER
        var p := origin + Vector3i(i % 6 - 3, 0, -2 - i / 6)
        w.set_block(p.x,111,p.z,Ids.STONE)
        action.target = {"pos":p + Vector3i.DOWN,"normal":Vector3i.UP,"id":Ids.STONE}
        var item = Stack.new(id,1)
        game.inventory.slots[action.active_slot()] = item
        game.inventory.changed.emit()
        check(action._try_place(item) and w.get_block(p.x,112,p.z) == id, Blocks.block_name(id))
        if Blocks.TOGGLE.has(id):
            action._toggle_panel(p,id)
            check(w.get_block(p.x,112,p.z) == Blocks.TOGGLE[id] and w.collision_height(p.x,112,p.z) == 0.0, "abre sem colisão")
            if id == Ids.DOOR:
                check(w.get_block(p.x,113,p.z) == Ids.DOOR_TOP_OPEN, "abre a folha superior")
            action._toggle_panel(p,Blocks.TOGGLE[id])
            check(w.get_block(p.x,112,p.z) == id and w.collision_height(p.x,112,p.z) > 0.0, "fecha com colisão")
        if id in [Ids.BARREL, Ids.CRATE]:
            check(Blocks.interaction_of(id) == Blocks.ACT_CHEST and game.get_chest_slots(p).size() == 27, "armazenamento")
        if id == Ids.LANTERN:
            check(p in w.chunks[Vector2i(p.x>>4,p.z>>4)].torches,"lanterna indexada")
    for frame in range(12):
        await physics_frame
    var foot := origin + Vector3i(2,0,3)
    w.set_block(foot.x,111,foot.z,Ids.STONE)
    w.set_block(foot.x,111,foot.z+1,Ids.STONE)
    w.set_block(foot.x,112,foot.z,Ids.STAIRS)
    var body = Body.new()
    body.pos = Vector3(foot) + Vector3(0.5,0.001,1.6)
    for frame in range(21):
        body.move(w, Vector3(0,-0.01,-0.05))
    check(body.pos.y > 112.99, "sobe os dois degraus sem salto")
    var world_id: String = game.world_id
    game.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    print("VILLAGE_BLOCKS failures=", failures)
    quit(int(failures > 0))
