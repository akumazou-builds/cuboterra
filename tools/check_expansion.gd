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
    current_scene._rd_slider.value = 6
    current_scene._on_create_confirm()
    await scene_changed
    var game = current_scene
    while not game.started:
        await physics_frame
    var hud = game.hud
    hud._reset_timing()
    for step in range(1001):
        hud._measure_frame(1+step*5000)
    check(hud._frame_summary.contains("200 FPS") and hud._frame_summary.contains("p95 5.00 ms"),"F3 mede intervalos reais de 5 ms")
    hud._reset_timing()
    check(hud._frame_times.is_empty() and hud._last_frame_us==0,"F3 reinicia a amostra")
    var w = game.world
    var action = game.interaction
    game.set_command_mode(true)
    var origin := Vector3i(floori(game.player.position.x),112,floori(game.player.position.z))
    w.set_block(origin.x,111,origin.z,Ids.STONE)
    game.player.teleport(Vector3(origin) + Vector3(0.5,0.01,0.5))
    game._on_open_ui(0,Vector3i.ZERO)
    var ui = game.inv_ui
    ui._category.select(13)
    ui._query.text = "la azul"
    ui._filter_catalog()
    check(ui._catalog_count.text == TranslationServer.translate("%d itens") % 2,"busca sem acentos nas lãs")
    ui._category.select(12)
    ui._filter_catalog()
    check(ui._catalog_count.text == TranslationServer.translate("Nenhum resultado"),"catálogo separa lã de vidro")
    ui.close()
    var craft = load("res://scripts/systems/crafting_system.gd")
    var wool: Dictionary = craft.match_grid([Stack.new(Ids.DYE+2),null,null,Stack.new(Ids.COLOR_WOOL)],2)
    check(wool.get("id")==Ids.COLOR_WOOL+2,"retingimento em diagonal")
    var tool: Dictionary = craft.match_grid([Stack.new(Ids.BOARDS+1),Stack.new(Ids.BOARDS),Stack.new(Ids.PLANKS),null,Stack.new(Ids.STICK),null,null,Stack.new(Ids.STICK),null],3)
    check(tool.get("id")==Ids.PICK_WOOD,"ferramenta comum com tábuas mistas")
    var book: Array = craft.available_recipes([Stack.new(Ids.BOARDS,2),Stack.new(Ids.BOARDS+2,1),Stack.new(Ids.STICK,2)])
    check(book.any(func(r): return r.id==Ids.PICK_WOOD and r.need.get(Ids.BOARDS)==2),"livro mostra a madeira disponível")
    var p := origin+Vector3i.RIGHT*3
    for x in range(-2,3):
        for z in range(-2,3):
            w.set_block(p.x+x,111,p.z+z,Ids.STONE)
    for turn in range(4):
        var stair := Ids.turn_stair(Ids.STEPS+1,turn)
        var dir := Vector3(Ids.UPHILL[turn])
        w.set_block(p.x,112,p.z,stair)
        var body := Body.new()
        body.pos = Vector3(p)+Vector3(.5,.001,.5)-dir*1.1
        for i in range(24):
            body.move(w,dir*.05+Vector3.DOWN*.01)
        check(body.pos.y>112.99,"subida no sentido %d"%turn)
        w.set_block(p.x,112,p.z,Ids.AIR)
        for index in [0,8]:
            var panel: int = Ids.PANELS+turn*10+index
            action.target = {"id":Ids.STONE,"pos":p+Vector3i.DOWN,"normal":Vector3i.UP}
            check(action._try_place(Stack.new(panel)),"colocação %d"%panel)
            action._toggle_panel(p,w.get_block(p.x,112,p.z),false)
            var opened: int = w.get_block(p.x,112,p.z)
            check(not Blocks.is_solid_block(opened) and Blocks.drop_for(opened,0,0)==[panel,1],"abertura e recuperação %d"%panel)
            if index==0:
                check(Blocks.drop_for(w.get_block(p.x,113,p.z),0,0)==[panel,1],"parte superior da porta")
                w.set_block(p.x,113,p.z,Ids.AIR)
            w.set_block(p.x,112,p.z,Ids.AIR)
    for x in range(-2,3):
        for z in range(-2,3):
            w.set_block(p.x+x,112,p.z+z,Ids.WATER)
    var boat = game.mobs.spawn_animal(10,Vector3(p)+Vector3(.5,.4,.5),{"boat_item":Ids.BOATS+3,"persistent":true})
    check(boat.start_ride(game.player) and game.mobs._guard_state(boat).boat_item==Ids.BOATS+3,"montar e salvar barco de nogueira")
    game.player.input_enabled = true
    for key in ["move_left","move_right"]:
        var yaw: float = boat.rotation.y
        Input.action_press(key)
        for i in range(10):
            boat.ride_step(game.player,.016)
        Input.action_release(key)
        check((boat.rotation.y-yaw)*(1 if key=="move_left" else -1)>0,"remada "+key)
        for i in range(11):
            boat.ride_step(game.player,.016)
    var before: Vector3 = boat.position
    Input.action_press("move_left")
    Input.action_press("move_right")
    for i in range(24):
        boat.ride_step(game.player,.016)
    Input.action_release("move_left")
    Input.action_release("move_right")
    check((boat.position-before).dot(-boat.global_basis.z)>.45,"dois remos avançam")
    boat.end_ride()
    game.player.mount = null
    var world_id: String = game.world_id
    game.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.6).timeout
    print("EXPANSION failures=",failures)
    quit(int(failures>0))
