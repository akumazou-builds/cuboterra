extends SceneTree
## Exercita a animação no jogador real sem mover a câmera por entrada simulada.
const Profile = preload("res://scripts/player/appearance.gd")
var failures := 0


func _initialize() -> void:
    run.call_deferred()


func check(value: bool, title: String) -> void:
    print("PASS " if value else "FAIL ",title)
    failures += int(not value)


func run() -> void:
    if FileAccess.file_exists(Profile.PATH) or not root.get_node("SaveManager").list_worlds().is_empty():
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
    p.frozen = false
    p.body.on_floor = true
    p.velocity = Vector3.ZERO
    p.apply_skin(Profile.defaults())
    var texture = p.skin_texture
    var eye: Vector3 = p.eye_position()
    var pos: Vector3 = p.global_position
    var height: float = p.body.height
    p._animate_player(.1)
    check(p._blink_in==2.8,"primeira pessoa suspende piscada")
    p.cycle_camera()
    p.cycle_camera()
    p._blink_in = .01
    p._animate_player(.02)
    check(p._blink_frame==1,"pálpebra intermediária")
    p._animate_player(.04)
    check(p._blink_frame==2 and p._face_box.mesh==p._blink_meshes[2],"olhos fechados")
    var preview = g.inv_ui._preview
    preview.sync(p)
    check(preview._counterpart(p._avatar,p._face_box).mesh==p._blink_meshes[0],"retrato de olhos abertos")
    p._animate_player(.12)
    check(p._blink_frame==0 and p.skin_texture==texture,"reabertura sem substituir textura")
    var paint := Profile.defaults()
    paint.paint[15*256+6] = Color.RED
    p.apply_skin(paint)
    check(not p._blink_enabled,"pintura nos olhos preservada")
    p.apply_skin(Profile.defaults())
    p._animate_player(.12)
    check(not is_equal_approx(p._avatar_arms[0].position.y,1.34),"respiração em repouso")
    p.sprinting = true
    p.velocity = Vector3(0,0,-5)
    p._animate_player(.2)
    check(p._avatar.rotation.x<-.1 and p._avatar_legs[0].scale.y==1.0,"inclinação da corrida")
    p.sprinting = false
    p.sneaking = true
    p.velocity = Vector3.ZERO
    p._animate_player(.2)
    check(p._avatar.position.y<-.2 and p._avatar_legs[0].scale.y<.75,"agachamento")
    p.sneaking = false
    p._landing = .22
    p._animate_player(.11)
    check(p._avatar.position.y<-.04,"absorção da queda")
    p._animate_player(.2)
    check(p.eye_position()==eye and p.global_position==pos and p.body.height==height,"mira e colisão intactas")
    p._swim_stroke = true
    p._animate_player(.2)
    check(p._avatar.rotation.x < -1.0 and p._avatar_arms[0].rotation.x != p._avatar_arms[1].rotation.x,"braçadas alternadas")
    p._swim_stroke = false
    p._animate_player(.2)
    check(is_zero_approx(p._avatar.rotation.x) and p.eye_position()==eye,"retorno do nado")
    var animal = load("res://scripts/systems/animal.gd")
    for kind in [animal.Kind.HORSE,animal.Kind.PONY,animal.Kind.BOAT]:
        var ride = g.mobs.spawn_animal(kind,pos,{"saddle":true,"dwarf":true})
        ride.rotation.y = p.rotation.y+.8
        p.mount = ride
        p._animate_player(.05)
        check(is_equal_approx(p._avatar.rotation.y,.8) and is_equal_approx(p._avatar_head.rotation.y,-.8),"corpo acompanha assento e cabeça acompanha mira %d"%kind)
        var hip: float = p._avatar.global_position.y+.745
        check(absf(hip-ride.global_position.y-ride.visual_seat_height())<.001,"quadril sobre assento %d"%kind)
        check((p._avatar_legs[0].rotation.z<-.5)==(kind!=animal.Kind.BOAT),"pose das pernas %d"%kind)
    p.mount = null
    p._animate_player(.05)
    check(is_zero_approx(p._avatar_legs[0].rotation.z) and p._avatar_legs[0].scale==Vector3.ONE,"pose depois de desmontar")
    p.cycle_camera()
    check(p.camera_view==0 and not p._avatar.visible,"retorno à primeira pessoa")
    p._turn_sway = Vector2(.24,-.16)
    p._animate_player(.1)
    var single_step: Vector2 = p._turn_sway
    p._turn_sway = Vector2(.24,-.16)
    for frame in 6:
        p._animate_player(.1 / 6.0)
    check(single_step.is_equal_approx(p._turn_sway) and single_step.x > 0.0,"retorno das mãos independente do FPS")
    var settings = root.get_node("Settings")
    var previous_motion = settings.view_motion
    settings.view_motion = 0
    p.in_water = true
    p.velocity = Vector3(0,0,-3)
    p._stride = 1.0
    p._animate_player(.05)
    check(is_zero_approx(p._arm_bob.y) and is_zero_approx(p._left_arm_bob.y),"passada na água respeita movimento de câmera desativado")
    var right: Vector2 = p._pose_view_hand(p._first_person_arm, p._wrist, 1.0, .35, .6, .2, .0, .3, .9)
    var left: Vector2 = p._pose_view_hand(p._left_arm, p._left_wrist, -1.0, .35, .6, .2, .0, .3, .9)
    var mirror := Vector3(1, -1, -1)
    check(right.is_equal_approx(left * Vector2(-1, 1))
        and p._left_arm.rotation.is_equal_approx(p._first_person_arm.rotation * mirror)
        and p._left_wrist.rotation.is_equal_approx(p._wrist.rotation * mirror),
        "Ataque espelha o mesmo arco nas duas mãos")
    settings.view_motion = previous_motion
    settings.animate_hands = false
    p._turn_sway = Vector2(.24,-.16)
    p.swing_arm()
    p._animate_player(.04)
    check(p._arm_bob.is_zero_approx() and p._left_arm_bob.is_zero_approx()
        and is_zero_approx(p._view_roll) and p._wrist.rotation.is_zero_approx(),
        "mãos fixas zeram deslocamento, rotação e gesto nas duas mãos")
    p._animate_player(.5)
    check(is_zero_approx(p._swing) and p.eye_position() == eye, "mãos fixas mantêm relógio e mira")
    settings.animate_hands = true
    p.swing_arm()
    p._animate_player(.1)
    p._animate_player(.05)
    check(not p._hands_still and not p._arm_bob.is_zero_approx(), "animação volta ao reativar")
    var id: String = g.world_id
    g.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(id)
    root.get_node("Sfx").stop_playback()
    await create_timer(.2).timeout
    print("PLAYER_MOTION failures=",failures)
    quit(int(failures>0))
