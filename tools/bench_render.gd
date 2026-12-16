extends SceneTree
## Quadro fixo com renderização real. Usar dados descartáveis e sem --fixed-fps.
## A cena é construída com a apresentação suspensa para evitar medir o carregamento.

func _initialize() -> void:
    run.call_deferred()


func run() -> void:
    if DisplayServer.get_name()=="headless" or not root.get_node("SaveManager").list_worlds().is_empty():
        printerr("Use uma sessão gráfica e um diretório de dados vazio para este benchmark.")
        quit(1)
        return
    DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
    RenderingServer.render_loop_enabled = false
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "121126"
    current_scene._rd_slider.value = 6
    current_scene._on_create_confirm()
    await scene_changed
    var game = current_scene
    var deadline := Time.get_ticks_msec()+180000
    while not game.started and Time.get_ticks_msec()<deadline:
        await process_frame
    if not game.started:
        printerr("Tempo esgotado ao entrar no mundo")
        quit(1)
        return
    var w = game.world
    var d = game.distant_surface
    game.player.creative = true
    game.player.flying = true
    game.player.teleport(Vector3(8.5,94,8.5))
    game.player.rotation.y = 0
    game.player.head.rotation.x = -.19
    game.sky.time_of_day = .44
    game.sky.running = false
    var ready := false
    for tick in range(60000):
        OS.delay_msec(2)
        await process_frame
        if tick>100 and d._settled and d._jobs.is_empty() and w._task_ids.is_empty() and w._mesh_queue.is_empty() and w._pending_gen.is_empty():
            ready = true
            break
    if not ready:
        printerr("O cenário não estabilizou a tempo")
        quit(1)
        return
    print("SCENE seed=121126 radius=6 pages=",d.draw_count()," cache_mib=",d.cache_mb()," screen=",root.size," driver=",RenderingServer.get_video_adapter_name())
    paused = true
    RenderingServer.render_loop_enabled = true
    var samples: Array[int] = []
    for i in range(28):
        var then := Time.get_ticks_usec()
        await process_frame
        if i>=4:
            samples.append(Time.get_ticks_usec()-then)
    samples.sort()
    print("RENDER samples=",samples.size()," p50_us=",samples[12]," p95_us=",samples[22],
        " draws=",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
        " primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
    var id: String = game.world_id
    game.queue_free()
    paused = false
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.3).timeout
    quit()
