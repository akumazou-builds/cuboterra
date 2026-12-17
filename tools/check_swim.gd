extends SceneTree
## Piscina temporária. Testa a entrada real e amostra um ciclo em passos uniformes.
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, title: String) -> void:
    print("PASS " if ok else "FAIL ",title)
    failures += int(not ok)


func run() -> void:
    if not root.get_node("SaveManager").list_worlds().is_empty():
        quit(2)
        return
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "1557406479"
    current_scene._rd_slider.value = 3
    current_scene._on_create_confirm()
    await scene_changed
    var g = current_scene
    while not g.started:
        await physics_frame
    var p = g.player
    p.set_process(false)
    p.set_physics_process(false)
    p.frozen = false
    p.input_enabled = true
    p.flying = false
    p.rotation = Vector3.ZERO
    p.head.rotation = Vector3.ZERO
    var x := floori(p.position.x)
    var z := floori(p.position.z)
    for dx in range(-1,2):
        for dz in range(-3,2):
            for y in range(106,112):
                g.world.set_block(x+dx,y,z+dz,Ids.STONE if y==106 else Ids.WATER)
    p.teleport(Vector3(x+.5,108,z+.5))
    p.set_active_hand(0)
    p.set_left_item(Ids.AIR)
    Input.action_press("sprint")
    Input.action_press("move_forward")
    for i in 18:
        p._physics_process(1.0/60)
        p._animate_player(1.0/60)
    Input.action_release("move_forward")
    Input.action_release("sprint")
    check(p._swim_stroke and p._swim_weight==1.0 and p.head_in_water,"Ctrl submerso inicia crawl")
    check(p._left_arm.visible and p._first_person_arm.visible,"as duas mãos aparecem")
    p._swim_phase = 0.0
    p._animate_player(0.0)
    p._update_camera()
    check(p._first_person_arm.position.z<p._left_arm.position.z,"alcance da mão em primeira pessoa")
    p.cycle_camera()
    var eye: Vector3 = p.eye_position()
    var body_pos: Vector3 = p.body.pos
    var vel: Vector3 = p.velocity
    var max_pitch := 0.0
    var min_gap := INF
    var reach := 0.0
    var ahead := 0.0
    var max_jump := 0.0
    var kicks := 0
    var previous := Vector3.ZERO
    var last_kick := 0.0
    var foot_range := 0.0
    var elbow := 0.0
    for i in 241:
        p._swim_phase = TAU*i/240.0
        p._animate_player(0.0)
        var a: Vector3 = p._avatar_wrist.global_position
        var b: Vector3 = p._left_world_wrist.global_position
        max_pitch = maxf(max_pitch,absf(p._avatar.global_basis.y.y))
        min_gap = minf(min_gap,minf(a.distance_to(p._avatar_head.global_position),b.distance_to(p._avatar_head.global_position)))
        ahead = maxf(ahead,p._avatar_head.global_position.z-minf(a.z,b.z))
        reach = maxf(reach,absf(a.z-b.z))
        elbow = maxf(elbow,p._elbows[0].pivot.rotation.x)
        var dy: float = p._knees[0].pivot.get_child(-1).global_position.y-p._knees[1].pivot.get_child(-1).global_position.y
        foot_range = maxf(foot_range,absf(dy))
        if i>0:
            max_jump = maxf(max_jump,previous.distance_to(a))
            if signf(last_kick)!=signf(dy):
                kicks += 1
        previous = a
        last_kick = dy
    print("Inclinação vertical, folga, alcance, passo, pernadas, amplitude ",[max_pitch,min_gap,reach,max_jump,kicks,foot_range])
    check(max_pitch<.001,"tronco horizontal durante o ciclo")
    check(ahead>.29,"mão ultrapassa o rosto na extensão")
    check(min_gap>.31 and reach>.85,"mãos afastadas da cabeça e extensão alternada")
    check(max_jump<.06 and elbow>.9,"recuperação contínua com cotovelo dobrado")
    check(kicks==6 and foot_range>.24,"seis pernadas com amplitude visível")
    check(p.eye_position()==eye and p.body.pos==body_pos and p.velocity==vel,"animação não altera física ou mira")
    var portrait = g.inv_ui._preview
    portrait.sync(p)
    check(not portrait._counterpart(p._avatar,p._knees[0].lower).visible,"retrato sem segmentos duplicados")
    p.cycle_camera()
    p.teleport(Vector3(x+.5,115,z+.5))
    p._physics_process(1.0/60)
    p._animate_player(.08)
    check(p._swim_weight>0 and p._swim_weight<1,"saída gradual")
    p._animate_player(.15)
    check(p._swim_weight==0 and not p._knees[0].active and not p._elbows[1].active,"membros restaurados em terra")
    p.cycle_camera()
    check(not p._left_arm.visible,"mão secundária vazia recolhida")
    var id: String = g.world_id
    g.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.2).timeout
    print("SWIM failures=",failures)
    quit(int(failures>0))
