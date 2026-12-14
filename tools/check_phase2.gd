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
    current_scene._seed_edit.text = "1"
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
    var obstacle := Body.new()
    obstacle.pos = game.player.body.pos+Vector3.RIGHT
    w.contacts.track(obstacle)
    game.player.body.move(w,Vector3.RIGHT*2,true)
    check(game.player.body.pos.distance_to(obstacle.pos)>=.599,"jogador não atravessa corpo hostil em movimento rápido")
    w.contacts.remove(obstacle)
    game.player.teleport(before)
    await workday(game)
    var world_id: String = game.world_id
    game.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.6).timeout
    print("PHASE2 failures=",failures)
    quit(int(failures>0))


func workday(game) -> void:
    var town = game.residents
    var w = game.world
    var info := Village.plan(w.generator,Vector2i.ZERO)
    game.mobs.difficulty = 0
    game.weather.kind = 0
    game.sky.time_of_day = .55
    game.player.flying = true
    game.player.teleport(Vector3(info.center)+Vector3(.5,3,.5))
    for tick in range(750):
        await physics_frame
        if town.people.size()==info.population:
            break
    check(town.people.has(1) and town.people.has(13),"lavrador e apicultor na vila")
    if not town.people.has(1) or not town.people.has(13):
        return
    var farm: Dictionary = town.production.plots[1]
    var yard: Dictionary = town.production.plots[13]
    var hive: Vector3i = yard.tasks[0][0]
    var crop: Vector3i = farm.tasks[0][0]
    check(w.get_block(hive.x,hive.y,hive.z)==Ids.HIVE and w.get_block(crop.x,crop.y,crop.z)==Ids.WHEAT,"lotes de produção")
    game.mobs.apiary._row(hive).level = 5
    w.set_block(hive.x,hive.y,hive.z,Ids.FULL_HIVE)
    game.sky.time_of_day = .62
    for tick in range(4500):
        town._process(.016)
        for actor in town.people.values():
            actor._physics_process(1.0/60.0)
            if actor.busy:
                actor.work_timer.stop()
                town.production.finish(actor)
    var distinct := true
    for actor in town.people.values():
        if w.contacts.contact(actor.body,actor.body.pos)!=null:
            distinct = false
    check(distinct,"moradores sem sobreposição ao fim do expediente")
    for actor in [town.people[1],town.people[13]]:
        print(actor.who.job," ",actor.position," destino ",actor.goal," tarefas ",actor.work_queue.size())
    check(w.get_block(crop.x,crop.y,crop.z)==Ids.AIR and game.get_chest_slots(farm.bin).any(func(s): return s!=null and s.id==Ids.WHEAT),"trigo retirado e entregue")
    check(w.get_block(hive.x,hive.y,hive.z)==Ids.HIVE and game.get_chest_slots(yard.bin).any(func(s): return s!=null and s.id==Ids.HONEY_BOTTLE),"colmeia esvaziada e mel entregue")
    game.play_time+=121
    town.people[1].choose(1)
    check(w.get_block(crop.x,crop.y,crop.z)==Ids.WHEAT,"próxima safra")
