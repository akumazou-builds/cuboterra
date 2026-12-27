extends SceneTree

const Ids = preload("res://scripts/core/ids.gd")
const Nav = preload("res://scripts/systems/mob_navigation.gd")
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func verify(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ",title)
    failures += int(not ok)


func run() -> void:
    var path := OS.get_user_data_dir().replace("\\","/")
    if not ("/qa/perf/data-" in path or path.begins_with("/tmp/")):
        quit(3)
        return
    var saves = root.get_node("SaveManager")
    var key = saves.create_world("Galeria QA",121126,Ids.MODE_CREATIVE,2,6)
    if key.is_empty() or not root.get_node("Game").start_world(key):
        quit(2)
        return
    await scene_changed
    var game = current_scene
    while not game.started:
        await physics_frame
    var p = game.player
    var w = game.world
    var mgr = game.mobs
    game._visit_landmark(KEY_G)
    for i in 360:
        await physics_frame
        if mgr._gallery_seen == 3:
            break
    verify(mgr._gallery_seen == 3, "Dupla na galeria")
    verify(w.get_block(-67,33,-10)==Ids.GOLD_ORE,"Veio de ouro")
    var deep := Vector3i(-53,-32,-12)
    for dx in range(-2,3):
        for dy in range(-2,3):
            w.set_block(deep.x+dx,deep.y+dy,deep.z,Ids.STONE if dy<0 else Ids.AIR)
    verify(w.hostile_floor(deep.x,deep.y-1,deep.z) and Nav._clear(w,deep),"Piso negativo e passagem")
    w.set_block(deep.x,deep.y,deep.z,Ids.DEEP_LAVA)
    verify(not Nav._supported(w,deep) and not w.hostile_floor(deep.x,deep.y-1,deep.z),"Lava bloqueia passagem e nascimento")
    for m in mgr.mobs.duplicate():
        m.queue_free()
    mgr.mobs.clear()
    await physics_frame
    p.teleport(Vector3(-52.5,32.001,-11.5))
    game.set_command_mode(false)
    var before: float = game.stats.health
    var actor = mgr._new_hostile(Vector3(-56.5,32.001,-11.5),true)
    actor.set_physics_process(false)
    actor._physics_process(.1)
    verify(game.stats.health == before and actor._windup>0,"Arco avisa antes do dano")
    w.set_block(-55,33,-12,Ids.STONE)
    actor._physics_process(.1)
    verify(game.stats.health == before and actor._windup==0,"Parede cancela disparo")
    w.set_block(-55,33,-12,Ids.AIR)
    for i in 55:
        actor._physics_process(.016)
    verify(game.stats.health < before,"Flecha acerta com passagem livre")
    actor.hurt(100,p.position)
    verify(not actor in mgr.mobs,"Baixa remove atacante")
    var sfx = root.get_node("Sfx")
    for cue in ["fish","bird","bone","squirrel","turtle","dive"]:
        verify(sfx._streams[cue].get_length() > .2, "Amostra "+cue)
    game.set_command_mode(true)
    game._visit_landmark(KEY_P)
    var shore = game.get_node("WaterSound")
    for i in 480:
        await physics_frame
        if shore.playing and sfx._next_ambient.has("fish") and sfx._next_ambient.has("turtle"):
            break
    verify(shore.playing and shore.bus=="SFX" and shore.stream.loop_end>0,"Margem ativa o loop do píer")
    verify(sfx._next_ambient.has("turtle"),"Remada próxima")
    verify(sfx._next_ambient.has("fish"),"Peixe voltou à água")
    p.teleport(Vector3(61.5,54.6,15.5))
    for i in 12:
        await physics_frame
        if shore._under:
            break
    verify(shore._under and shore._level<.05,"Mergulho abafa a margem")
    game.queue_free()
    await process_frame
    await process_frame
    sfx.stop_playback()
    print("Galeria • ",failures," falhas")
    quit(int(failures>0))
