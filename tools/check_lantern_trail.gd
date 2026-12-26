extends SceneTree
## Uma partida isolada passa pelas três paradas e reabre antes e depois do resgate.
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
    check(game.inventory.count_of(Ids.IRON_INGOT)==12 and not game.lantern_trail.claim(),"12 lingotes ao reabrir, sem duplicação")
    game.queue_free()
    await process_frame
    await process_frame
    saves.delete_world(id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.4).timeout
    print("Rota das Lanternas | falhas=",failures)
    quit(int(failures>0))
