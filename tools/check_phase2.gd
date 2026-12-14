extends SceneTree
## Exercita a colocação em mundo descartável sem acesso aos mundos do jogador.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const Village = preload("res://scripts/voxel/villages.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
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
    var seat := origin+Vector3i.RIGHT
    var before: Vector3 = game.player.position
    for id in [Ids.CHAIR,Ids.BENCH]:
        w.set_block(seat.x,seat.y,seat.z,id)
        action.target = {"pos":seat,"id":id}
        action._use_pending = true
        action._handle_use(.016)
        check(game.player.seated,"sentar %d"%id)
        w.set_block(seat.x,seat.y,seat.z,Ids.AIR)
        check(not game.player.seated and game.player.position==before,"levantar ao remover assento")
    check(Blocks.interaction_of(Ids.TABLE)==Blocks.ACT_WORKBENCH,"mesa abre fabricação")
    game.set_command_mode(false)
    for id in [Ids.BREAD,Ids.APPLE_PIE,Ids.BERRY_TART,Ids.MUSHROOM_STEW]:
        game.stats.hunger = 1
        game.inventory.slots[action.active_slot()] = Stack.new(id,1)
        action.target = {}
        Input.action_press("use")
        action._handle_use(1.7)
        Input.action_release("use")
        check(game.stats.hunger>1 and game.inventory.get_stack(action.active_slot())==null,"comer %d"%id)
    game.set_command_mode(true)
    var world_id: String = game.world_id
    game.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.6).timeout
    print("PHASE2 failures=",failures)
    quit(int(failures>0))
