extends SceneTree
## Uma partida isolada passa pelas três paradas e reabre antes e depois do resgate.
const Book = preload("res://scripts/living/descent.gd")
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(condition: bool, title: String) -> void:
    print("PASS " if condition else "FAIL ",title)
    failures += int(not condition)


func load_game(id: String) -> Node:
    root.get_node("Game").start_world(id)
    await scene_changed
    while not current_scene.started:
        await physics_frame
    return current_scene


func run() -> void:
    var saves = root.get_node("SaveManager")
    var id: String = saves.create_world("Teste da rota",121126,Ids.MODE_CREATIVE,0,6)
    var game = await load_game(id)
    var trail = game.lantern_trail
    check(not trail.ring_bell(),"O sino exige os seis selos e o Jardim restaurado")
    check(Book.waypoint(Vector3(8.5,65.,11.5),0,0)==Vector3(8.5,64.,-11.5),"bússola aponta à boca da mina")
    check(Book.waypoint(Vector3(-98.5,32.,-11.5),1,1)==Vector3(-98.5,32.,-26.5),"curva norte")
    check(Book.waypoint(Vector3(-102.,32.,-26.5),1,1)==Vector3(-111.5,32.,-26.5),"curva oeste")
    check(Book.next([3,1,2,1,1,1,0])==2,"selo esquecido tem prioridade")
    trail.open()
    var tabs = trail._journal.find_child("Journal",true,false)
    check(paused and tabs.current_tab==0,"Rota das Lanternas preservada na superfície")
    tabs.current_tab = 1
    var page = tabs.get_child(1)
    for i in 7:
        page.find_child("Guardian"+str(i),true,false).pressed.emit()
        check(page._title.text==Book.boss(i) and page._picture.texture.get_width()==192,"retrato "+str(i+1))
    page.find_child("Track",true,false).pressed.emit()
    await process_frame
    check(not paused and trail.following and trail._guide.visible,"ativar guia fecha o diário")
    trail.open()
    tabs = trail._journal.find_child("Journal",true,false)
    check(tabs.current_tab==1,"objetivo ativo abre na descida")
    tabs.get_child(1).find_child("Track",true,false).pressed.emit()
    await process_frame
    check(not trail.following and not trail._guide.visible,"ocultar guia devolve controle")
    check(game.inventory.count_of(Ids.COPPER_INGOT)==2 and game.inventory.count_of(Ids.COPPER_ORE)==0,"boas-vindas com lingotes")
    var settings = root.get_node("Settings")
    settings.animate_animals = false
    settings.coast_animals = false
    game._visit_landmark(KEY_P)
    await create_timer(.6).timeout
    var cove = trail.get_child(0)
    check(not cove.visible and game.meta.get("turtles",0)==0,"fauna desligada não concede avistamento")
    settings.coast_animals = true
    for i in 3:
        var animal: Array = cove.DATA.turtles[i]
        var t := i*2.1
        var p := Vector3(animal[1]+cos(t)*.94,57.24,animal[2]+sin(t)*1.16)
        var dir: Vector3 = (p-game.player.camera.global_position).normalized()
        game.player.rotation.y = atan2(-dir.x,-dir.z)
        game.player.head.rotation.x = asin(dir.y)
        await create_timer(.4).timeout
        check((int(game.meta.get("turtles",0))&(1<<i))!=0,"casco %d" % i)
    game._visit_landmark(KEY_N)
    await create_timer(.3).timeout
    check(cove.multimesh.visible_instance_count>60,"lanternas após a terceira descoberta")
    settings.sky_lanterns = false
    await create_timer(.3).timeout
    check(cove.multimesh.visible_instance_count==51,"remover só as lanternas")
    game._visit_landmark(KEY_N)
    var mask := 0
    for code: int in [KEY_C,KEY_M,KEY_L]:
        game._visit_landmark(code)
        await create_timer(.45).timeout
        mask |= {KEY_M:1,KEY_L:2,KEY_C:4}[code]
        check(int(game.meta.get("lanterns",0)) == mask,"visita %d" % mask)
        var p := Vector3i((game.LANDMARKS[code][0] as Vector3).floor())
        check(game.world.get_block(p.x,p.y,p.z) == 0 and game.world.get_block(p.x,p.y+1,p.z) == 0 and game.world.get_block(p.x,p.y-1,p.z) > 0,"chegada livre %s" % p)
    check(not trail.claim(),"longe da vila")
    game._visit_landmark(KEY_H)
    game.inventory.clear()
    game.inventory.add_item(Ids.STONE,9999)
    check(not trail.claim() and game.meta.get("lanterns")==7 and game.inventory.count_of(Ids.IRON_INGOT)==0,"mochila cheia mantém o prêmio")
    check(game.save_game(),"salvar antes de resgatar")
    game = await load_game(id)
    game.inventory.clear()
    trail = game.lantern_trail
    game.set_command_mode(false)
    game.stats.hunger = 1
    game.inventory.add_item(Ids.APPLE,3)
    var action = game.interaction
    for interruption in ["slot","pause","journal","finish"]:
        action.select(0)
        action.target = {}
        Input.action_press("use")
        action._handle_use(1.7 if interruption == "finish" else .5)
        Input.action_release("use")
        if interruption == "finish":
            check(game.inventory.count_of(Ids.APPLE)==2 and game.stats.hunger>1,"come uma maçã após cancelar")
            break
        check(action._eat_time>0 and game.hud._bar_holder.visible,"início do consumo")
        if interruption == "slot":
            action.select(1)
        elif interruption == "pause":
            game._pause()
            game._resume()
        else:
            var j := InputEventKey.new()
            j.pressed = true
            j.keycode = KEY_J
            game._input(j)
            await process_frame
            check(paused and not game.player.input_enabled,"diário pausa")
            if paused:
                trail._close()
        check(game.inventory.count_of(Ids.APPLE)==3 and action._eat_time==0 and not game.hud._bar_holder.visible,"cancelar por "+interruption)
    check(not paused and game.player.input_enabled,"fechar devolve o controle")
    check(trail.claim() and not trail.claim(),"entrega única")
    game = await load_game(id)
    check(int(game.meta.get("turtles",0))==7,"observação persiste ao reabrir")
    check(game.inventory.count_of(Ids.IRON_INGOT)==12 and not game.lantern_trail.claim(),"12 lingotes ao reabrir, sem duplicação")
    game.queue_free()
    await process_frame
    await process_frame
    saves.delete_world(id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.4).timeout
    print("Rota das Lanternas | falhas=",failures)
    quit(int(failures>0))
