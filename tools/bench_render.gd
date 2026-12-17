extends SceneTree
## Quadro fixo com renderização real. Usar dados descartáveis e sem --fixed-fps.
## A cena é construída com a apresentação suspensa para evitar medir o carregamento.
## Após --, use --village para a vila, --capture para PNG e --verify-sides para comparar.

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
    var args := OS.get_cmdline_user_args()
    var village := "--village" in args
    var seed_text := "1557406479" if village else "121126"
    var radius := 3 if village else 6
    if village:
        root.get_node("Settings").fov = 100.0
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = seed_text
    current_scene._rd_slider.value = radius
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
    if village:
        game.player.teleport(Vector3(25.2,72.5,10.7))
        game.player.rotation.y = -2.32
        game.player.head.rotation.x = -.535
        game.sky.time_of_day = (8.0+2.0/60.0)/24.0
        root.get_node("Settings").resolution = Vector2i(1366,768)
        root.size = Vector2i(1366,768)
        root.content_scale_size = root.size
        game.set_command_mode(true)
    else:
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
    if not ready or d._wanted.is_empty() or d.draw_count()!=d._wanted.size():
        printerr("Cenário incompleto. Regiões ativas ",d.draw_count()," de ",d._wanted.size())
        quit(1)
        return
    print("SCENE seed=",seed_text," radius=",radius," fov=",d.camera.fov," pages=",d.draw_count()," cache_mib=",d.cache_mb()," screen=",root.size," driver=",RenderingServer.get_video_adapter_name())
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
    if "--capture" in args:
        var capture := "user://bench_render.png"
        var error := root.get_texture().get_image().save_png(capture)
        if error != OK:
            printerr("Erro de captura ",error)
            quit(1)
            return
        print("CAPTURE ",ProjectSettings.globalize_path(capture))
    if "--verify-sides" in args:
        await _verify_sides(d)
    var id: String = game.world_id
    game.queue_free()
    paused = false
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.3).timeout
    quit()


# Medir fora da amostra de desempenho. A máscara local e a geometria das
# flores permanecem iguais. Só muda o envio das faces de costas para a câmera.
func _verify_sides(surface) -> void:
    var previous := Engine.time_scale
    Engine.time_scale = 0.0
    for frame in 3:
        await process_frame
    var baseline := root.get_texture().get_image()
    var hidden: Array[MeshInstance3D] = []
    for page in surface._pages.values():
        if page.node.visible:
            for part in page.node.get_children():
                if is_instance_of(part,surface.BackFaces) and not part.visible and not part.covered:
                    hidden.append(part)
                    part.show()
    for frame in 3:
        await process_frame
    var reference := root.get_texture().get_image()
    var changed := 0
    if baseline.get_data()!=reference.get_data():
        for y in baseline.get_height():
            for x in baseline.get_width():
                if baseline.get_pixel(x,y)!=reference.get_pixel(x,y):
                    changed += 1
    print("SIDES groups=",hidden.size()," different_pixels=",changed," total=",baseline.get_width()*baseline.get_height(),
        " reference_primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
    for part in hidden:
        part.hide()
    Engine.time_scale = previous
