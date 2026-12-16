extends SceneTree
## Cobertura dos centros de chunks num leque de 90 graus a até 512 blocos à frente.
## Voo sintético acima das montanhas. Usar dados vazios e relógio real, sem --fixed-fps.
const SPEED := 272.0
const DURATION := 12.25
const WARMUP := 3.0

func _initialize() -> void:
    run.call_deferred()


func run() -> void:
    if not root.get_node("SaveManager").list_worlds().is_empty():
        printerr("Escolha um diretório de teste sem mundos.")
        quit(1)
        return
    Engine.max_fps = 60
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "121126"
    current_scene._rd_slider.value = 6
    current_scene._on_create_confirm()
    await scene_changed
    var game = current_scene
    var deadline := Time.get_ticks_msec()+90000
    while not game.started and Time.get_ticks_msec()<deadline:
        await process_frame
    if not game.started:
        quit(1)
        return
    var p = game.player
    var d = game.distant_surface
    var w = game.world
    var args := OS.get_cmdline_user_args()
    var speed := 13.0 if "--normal" in args else SPEED
    var start := Vector3(8.5,145,8.5)
    p.creative = true
    p.flying = true
    p.teleport(start)
    p.rotation.y = 0
    p.head.rotation.x = -.25
    p.set_physics_process(false)
    var points: Array[Vector2i] = []
    for ahead in range(1,33):
        for side in range(-ahead,ahead+1):
            if side*side+ahead*ahead <= 1024:
                points.append(Vector2i(side,-ahead))
    var begin := Time.get_ticks_usec()
    var next := .0
    var total := 0
    var ready := 0
    var final_detail := 0
    var forest := 0
    var worst := 1.0
    var gaps := 0
    var start_95 := -1.0
    var peak := 0
    while true:
        var seconds := (Time.get_ticks_usec()-begin)*.000001
        var distance := clampf(seconds-WARMUP,0.0,DURATION)*speed
        var back := "--turn" in args and distance>=speed*DURATION*.5
        p.rotation.y = PI if back else 0.0
        p.position = start + Vector3.FORWARD*(speed*DURATION-distance if back else distance)
        p.body.pos = p.position
        await process_frame
        if seconds < next:
            continue
        next += .1
        var center := Vector2i(floori(p.position.x)>>4,floori(p.position.z)>>4)
        var covered := 0
        var refined := 0
        for point in points:
            var key := center-point if back else center+point
            var patch := Vector2i(key.x>>4,key.y>>4)
            var page = d._pages.get(patch)
            if w.has_surface_uploaded(key):
                covered += 1
                if distance>0:
                    forest += 1
                refined += 1
            elif page != null and page.node.visible:
                covered += 1
                if distance>0 and page.key.y<=4:
                    forest += 1
                if page.key.y <= d.spacing_for(patch.distance_squared_to(d._origin)):
                    refined += 1
        var ratio := float(covered)/points.size()
        if ratio>=.95 and start_95<0.0:
            start_95 = seconds
        if distance > 0:
            ready += covered
            final_detail += refined
            total += points.size()
            worst = minf(worst,ratio)
            gaps += int(covered<points.size())
        peak = maxi(peak,OS.get_static_memory_usage())
        if int(round(seconds*10))%20==0:
            print("SAMPLE elapsed=",snappedf(seconds,.01)," blocks=",roundi(distance)," visible=",covered," target=",refined," / ",points.size()," pages=",d.draw_count())
        if seconds>=WARMUP+DURATION:
            break
    print("STREAM seed=121126 speed=",speed," blocks=",speed*DURATION," samples=",total," coverage_pct=",100.0*ready/total,
        " local_or_trees_pct=",100.0*forest/total," worst_pct=",100*worst," target_pct=",100.0*final_detail/total," incomplete_samples=",gaps," first95_s=",start_95," godot_mib=",peak/1048576.0)
    var failed := false
    if "--settle" in args:
        var stop := Time.get_ticks_msec()
        while (not d._settled or not d._jobs.is_empty()) and Time.get_ticks_msec()-stop<90000:
            await process_frame
        var full := 0
        for patch in d._wanted:
            if d._pages.has(patch) and d._pages[patch].key == d._wanted[patch] and d._pages[patch].node.visible:
                full += 1
        print("SETTLE final=",full," / ",d._wanted.size()," ms=",Time.get_ticks_msec()-stop)
        failed = full!=d._wanted.size()
        # As revisões anteriores à montagem progressiva não tinham essas filas.
        if "_staging" in d:
            failed = failed or not d._staging.is_empty()
        if "_next" in d:
            failed = failed or not d._next.is_empty()
    game.queue_free()
    await process_frame
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(.3).timeout
    quit(int(failed))
