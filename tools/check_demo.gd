extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Nav = preload("res://scripts/systems/mob_navigation.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Items = preload("res://scripts/systems/item_database.gd")
var failed := 0

func _initialize():
    run.call_deferred()

func check(ok: bool, name: String):
    print("PASS " if ok else "FAIL ",name)
    failed += int(not ok)

func run():
    seed(121126)
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "121126"
    current_scene._on_create_confirm()
    await scene_changed
    var g = current_scene
    while not g.started:
        await physics_frame
    var w = g.world
    var p = g.player
    var x := floori(p.position.x)
    var z := floori(p.position.z)
    for a in range(-7,9):
        for b in range(-6,7):
            w.set_block(x+a,106,z+b,Ids.STONE)
    # Uma vala de três células tem água no meio e aberturas secas nas extremidades.
    for b in range(-1,2):
        w.set_block(x,106,z+b,Ids.AIR)
    w.set_block(x,106,z,Ids.WATER)
    var start := Vector3i(x-3,107,z)
    var goal := Vector3i(x+3,107,z)
    var cow = g.mobs.spawn_animal(1,Vector3(start)+Vector3(.5,.002,.5))
    var walk: Array = Nav.route(w,start,goal,cow.body)
    var safe: bool = walk.size()>0 and walk.back()==goal
    for n in walk:
        safe = safe and (n.x!=x or absi(n.z-z)>1)
    check(safe,"rota terrestre contorna água e vãos")
    check(not Nav.direct(w,cow.body,cow.body.pos,Vector3.RIGHT,6),"atalho inseguro recusado")
    cow._land_goal=goal
    cow._reroute=true
    cow._wander_time=25
    var dry := true
    var reached := false
    for i in range(675):
        await physics_frame
        dry = dry and cow.position.y>106.95 and not w.water_contains(cow.position+Vector3.UP*.1)
        if Vector2(cow.position.x-x-3.5,cow.position.z-z-.5).length()<.24:
            reached=true
            break
    check(dry and reached,"vaca percorre o desvio até o destino")
    var zombie = load("res://scripts/systems/mob.gd").new()
    g.mobs.add_child(zombie)
    zombie.position = Vector3(start)+Vector3(.5,.002,.5)
    zombie.setup(g.mobs,w,p,1.0)
    g.sky.time_of_day=0.0
    g.sky.running=false
    p.creative=false
    p.teleport(Vector3(goal)+Vector3(.5,.002,.5))
    var zombie_dry := true
    var arrived := false
    for i in range(550):
        await physics_frame
        zombie_dry = zombie_dry and zombie.position.y>=106.95 and not w.water_contains(zombie.position+Vector3.UP*.1)
        if zombie.position.distance_to(p.position)<1.6:
            arrived=true
            break
    check(zombie_dry and arrived,"zumbi persegue pela margem seca")
    zombie.queue_free()
    g.sky.time_of_day=.45
    var horse = g.mobs.spawn_animal(3,Vector3(x-4,107.002,z+4))
    var mare = g.mobs.spawn_animal(3,Vector3(x-2,107.002,z+4))
    var now: float = g.play_time
    check(not g.mobs.feed_for_breeding(horse,Ids.STONE,now),"rejeita alimento incorreto")
    check(g.mobs.feed_for_breeding(horse,Ids.APPLE,now),"alimentação de cavalo")
    var count := 0
    for child in horse.get_children():
        count+=int(child is Sprite3D)
    check(count==4,"quatro corações disparados pela alimentação")
    var size_before: int = g.mobs.animals.size()
    check(g.mobs.feed_for_breeding(mare,Ids.APPLE,now) and g.mobs.animals.size()==size_before+1,"cruzamento gera um filhote")
    for idx in range(3):
        var id: int=[Ids.SAND,Ids.GRAVEL,Ids.CEMENT][idx]
        var bx := x-5+idx*2
        w.set_block(bx,111,z-4,id)
    for i in range(120):
        await physics_frame
    for idx in range(3):
        var id: int=[Ids.SAND,Ids.GRAVEL,Ids.CEMENT][idx]
        check(w.get_block(x-5+idx*2,107,z-4)==id,"queda até o piso de "+Items.item_name(id))
    w.set_block(x-1,107,z-5,Ids.WATER)
    check(w.get_block(x-1,107,z-4)==Ids.CONCRETE,"água adjacente endurece cimento")
    w.set_block(x-1,106,z-4,Ids.AIR)
    w.set_block(x+5,110,z+4,Ids.WATER)
    w.set_block(x+5,110,z+4,Ids.CEMENT)
    check(w.get_block(x+5,110,z+4)==Ids.CONCRETE,"pó colocado na água endurece")
    var recipe = Craft.match_grid([Stack.new(Ids.GRAVEL),null,Stack.new(Ids.SAND),null],2)
    check(recipe.get("id")==Ids.CEMENT and recipe.get("n")==2,"receita de cimento em grade 2x2")
    for id in [Ids.CEMENT,Ids.CONCRETE,Ids.BRICKS,Ids.POLISHED_STONE]:
        check(id in Items.creative_list(),"catálogo de "+Items.item_name(id))
    g.creative=true
    var ui=g.inv_ui
    ui.open(0)
    var cached=ui._palette_group
    var shown := []
    for view in cached.find_children("*","Control",true,false):
        if view.has_meta("palette_id") and view.is_visible_in_tree():
            shown.append(view.stack.id)
    check(shown == Items.creative_list() and shown.has(Ids.NUT) and shown.has(Ids.SQUIRREL_EGG) and shown.has(Ids.ZOMBIE_EGG) and shown.has(Ids.SKELETON_EGG),"slots do Criativo aberto, inclusive noz e ovos")
    var source = ui._views[0]
    g.inventory.slots[9]=Stack.new(Ids.SWORD_IRON,1,18,2)
    g.inventory.slots[0]=Stack.new(Ids.APPLE,4)
    var old=g.inventory.slots[0]
    check(ui.quick_transfer(source,0) and g.inventory.slots[0].durability==18 and g.inventory.slots[0].protection==2 and g.inventory.slots[9]==old,"atalho troca pilhas e conserva desgaste e encantamento")
    var view = ui._views[1]
    g.inventory.slots[10]=Stack.new(Ids.BRICKS,3)
    await process_frame
    await process_frame
    var motion:=InputEventMouseMotion.new()
    motion.position=view.get_global_rect().get_center()
    root.push_input(motion,true)
    var key:=InputEventKey.new()
    key.keycode=KEY_2
    key.pressed=true
    root.push_input(key,true)
    check(g.inventory.slots[1]!=null and g.inventory.slots[1].id==Ids.BRICKS,"tecla 2 sobre o item chega ao segundo slot")
    ui.close()
    ui.open(0)
    check(cached==ui._palette_group,"reutiliza a paleta criativa")
    ui.close()
    var expired := true
    for child in horse.get_children():
        expired = expired and not child is Sprite3D
    check(expired,"corações são removidos após a animação")
    check(w.get_block(x-1,107,z-4)==Ids.CONCRETE,"concreto suspenso mantém posição")
    check(g.sky._clouds.multimesh.instance_count == 80 * 4,"nuvens em um MultiMesh")
    var audio=root.get_node("Sfx")
    for species in ["horse","cow","ox","sheep","bee","ness"]:
        var bank=audio._recordings.get(species,[])
        check(not bank.is_empty() and bank[0] is AudioStreamOggVorbis and bank[0].get_length()>.30,"áudio carregado de "+species)
    if OS.get_environment("CT_SCREENSHOT")!="":
        var cam:=Camera3D.new()
        g.add_child(cam)
        cam.global_position=horse.position+Vector3(4.8,2.25,-4.4)
        cam.look_at(horse.position+Vector3.UP*1.6)
        cam.current=true
        g.sky.time_of_day=.5
        await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png(OS.get_environment("CT_SCREENSHOT"))
    print("DEMO failures=",failed)
    current_scene.queue_free()
    await process_frame
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.16).timeout
    quit(int(failed>0))
