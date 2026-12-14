extends SceneTree
## Exercita o ciclo real do céu e as tentativas naturais em uma coluna controlada.
const Ids = preload("res://scripts/core/ids.gd")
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
    current_scene._diff_opt.select(0)
    current_scene._rd_slider.value = 5
    current_scene._on_create_confirm()
    await scene_changed
    var game = current_scene
    while not game.started:
        await physics_frame
    var w = game.world
    var manager = game.mobs
    var at := Vector3i(game.player.position.floor())
    at.y = 112
    w.set_block(at.x,111,at.z,Ids.STONE)
    game.player.teleport(Vector3(at)+Vector3(.5,.01,.5))
    seed(77)
    var angle := randf() * TAU
    var d := randf_range(18.0,30.0)
    var target := Vector3i(floori(at.x+.5+cos(angle)*d),112,floori(at.z+.5+sin(angle)*d))
    for frame in range(900):
        var ready: bool = w.is_simulation_active(target.x,target.z)
        for dx in [-10,0,10]:
            for dz in [-10,0,10]:
                ready = ready and w.get_block(target.x+dx,112,target.z+dz) >= 0
        if ready:
            break
        await physics_frame
    w.set_block(target.x,110,target.z,Ids.STONE)
    w.set_block(target.x,111,target.z,Ids.STONE)
    game.sky.running = false
    game.sky.time_of_day = 0
    game.sky.update_sky(0)
    manager._process(0)
    check(w.local_light(target) == 2, "meia-noite pelo ciclo do céu")
    manager._spawn_tick()
    check(manager.mobs.is_empty() and manager._spawn_timer.is_stopped(), "Pacífico sem nascimento")
    game.set_difficulty(4)
    w.set_block(target.x+1,112,target.z,Ids.TORCH)
    seed(77)
    manager._try_spawn()
    check(manager.mobs.is_empty(), "tocha bloqueia a tentativa na superfície")
    w.set_block(target.x+1,112,target.z,Ids.AIR)
    seed(77)
    manager._spawn_tick()
    check(manager.mobs.size() == 1 and Vector3i(manager.mobs[0].position.floor()) == target, "nascimento natural sob a lua")
    game.sky.time_of_day = .5
    game.sky.update_sky(0)
    manager._process(0)
    manager._spawn_tick()
    check(w.local_light(target) == 9 and manager.mobs.size() == 1, "sol impede novas criaturas")
    w.set_block(at.x,116,at.z,Ids.STONE)
    w.set_block(target.x,116,target.z,Ids.STONE)
    manager.clear_all()
    await process_frame
    seed(77)
    manager._spawn_tick()
    check(w.local_light(target) == 1 and manager.mobs.size() == 1 and Vector3i(manager.mobs[0].position.floor()) == target, "caverna escura permite nascimento mesmo de dia")
    check(not manager.spawn_hostile(target,false), "ovo continua exigindo superfície")
    game.queue_free()
    await process_frame
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(.3).timeout
    quit(int(failures > 0))
