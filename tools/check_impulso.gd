extends SceneTree
## Movimento por passos de 1/60 s, encantamentos, coleta e recarga em perfil descartável.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Tools = preload("res://scripts/systems/tool_enchantments.gd")
const Enchant = preload("res://scripts/systems/command_enchant.gd")
var failures := 0
var checks := 0
var game
var ui
var inv


func _initialize() -> void:
    run.call_deferred()


func check(condition: bool, label: String) -> void:
    checks += 1
    failures += int(not condition)
    print("PASS " if condition else "FAIL ",label)


# O último bloco antes do vão é z=9. Quatro células vazias, z=5..8.
func jump(run_fast: bool, edge: float, chain := false, hold := false) -> bool:
    var p = game.player
    p.teleport(Vector3(8.5,110.001,12.5))
    p.rotation.y = 0
    const dt := 1.0/60.0
    for i in 6:
        p._physics_process(dt)
    Input.action_press("move_forward")
    if run_fast:
        Input.action_press("sprint")
    var takeoff := 0.0
    var landed := false
    var buffered := false
    var first := 0.0
    for i in 130:
        if i == 3:
            Input.action_release("sprint")
        var z: float = p.position.z
        if takeoff == 0.0 and z <= 9.0 + edge:
            takeoff = z
            Input.action_press("jump")
        if chain and not hold and not buffered and p.velocity.y < -6.0 and p.position.y < 110.50:
            buffered = true
            Input.action_press("jump")
        p._physics_process(dt)
        if not hold:
            Input.action_release("jump")
        if takeoff > 0.0 and p.velocity.y > 0.0 and first == 0.0:
            first = -p.velocity.z
        elif landed and chain and p.velocity.y > 0.0:
            check(-p.velocity.z >= first and -p.velocity.z < 8.5, "salto encadeado conserva o impulso dentro do limite")
            break
        if takeoff > 0.0 and p.body.on_floor and p.position.z < 5.0 and not landed:
            landed = true
            print("JUMP speed=",first," edge=",takeoff-9.0," range=",takeoff-p.position.z," landing=",p.position.z)
            if not chain:
                break
        if p.position.y < 109.7:
            print("MISSED speed=",first," edge=",takeoff-9.0," reach=",takeoff-p.position.z)
            break
    Input.action_release("jump")
    if hold:
        check(p.velocity.y > 0.0, "segurar Espaço com corrida emenda o próximo salto")
    elif chain:
        check(buffered and p.velocity.y>0.0, "Espaço pouco antes de pousar dispara na aterrissagem")
    Input.action_release("move_forward")
    Input.action_release("sprint")
    p._physics_process(dt)
    check(not p.sprinting, "parar cancela Ctrl")
    return landed


func movement() -> void:
    var p = game.player
    p.set_physics_process(false)
    root.get_node("Settings").auto_jump = false
    for x in range(7,11):
        for z in range(0,15):
            game.world.set_block(x,109,z,Ids.STONE if z < 5 or z >= 9 else Ids.AIR)
    check(not jump(false,0.45), "caminhada não atravessa o vão")
    check(jump(true,0.55,true), "corrida sobre quatro blocos sem pisar na quina")
    check(jump(true,0.55,true,true), "salto correndo com Espaço mantido")
    check(jump(true,-0.42), "tolerância logo depois de sair do chão")
    p.teleport(Vector3(8.5,110.001,12.5))
    for i in 5:
        p._physics_process(1.0/60.0)
    Input.action_press("jump")
    p._physics_process(1.0/60.0)
    Input.action_release("jump")
    p._physics_process(1.0/60.0)
    var rising: float = p.velocity.y
    Input.action_press("jump")
    p._physics_process(1.0/60.0)
    check(p.velocity.y < rising and is_zero_approx(p.velocity.z), "sem salto duplo ou propulsão parado")
    Input.action_release("jump")
    p.set_physics_process(true)


func pick_stroke() -> void:
    var p = game.player
    p.head.rotation.x = 0.0
    p.velocity = Vector3.ZERO
    p._stride_weight = 0.0
    p._landing = 0.0
    var ids := [Ids.PICK_WOOD, Ids.PICK_STONE, Ids.PICK_IRON]
    for i in 4:
        ids.append(Ids.EXTRA_TOOL_FIRST + i * 4)
    for hand in 2:
        p.set_active_hand(hand)
        for id in ids:
            p.set_held_item(id if hand == 0 else Ids.AIR)
            p.set_left_item(id if hand == 1 else Ids.AIR)
            p._equip_right = 0.0
            p._equip_left = 0.0
            for view in 2:
                p.camera_view = view
                p._swing = 0.0
                p.swing_arm()
                var model = p._held_first_person if hand == 0 else p._left_view_item
                if view == 1:
                    model = p._held_world if hand == 0 else p._left_world_item
                var frame = p.camera if view == 0 else p
                var x: float = model.mesh.get_aabb().size.x * (-0.5 if hand == 0 else 0.5)
                var tip := Vector3(x, 0.137, 0.0)
                var back := Vector3(-x, 0.137, 0.0)
                var depth := []
                var aligned := false
                for phase in [0.23, 0.50, 0.72]:
                    p._swing = (1.0-phase) * p.SWING_DURATION
                    p._animate_player(0.0)
                    p._update_camera()
                    var local: Transform3D = frame.global_transform.affine_inverse() * model.global_transform
                    var point := local * tip
                    depth.append(-point.z)
                    if phase == 0.50:
                        var axis := (point - local * back).normalized()
                        aligned = axis.dot(Vector3.FORWARD) > 0.85 and point.z < (local * Vector3.UP * 0.30).z - 0.20
                        if view == 0:
                            aligned = aligned and absf(point.x) < 0.06 and absf(point.y) < 0.07
                check(aligned and depth[1] > depth[0]+0.28 and depth[1] > depth[2]+0.04,
                    "ponta avança, lidera e recua · ID %d · mão %d · câmera %d" % [id,hand,view])
    p.camera_view = 0
    p._swing = 0.0
    p.set_active_hand(0)
    p.set_left_item(Ids.AIR)


func enchantments() -> void:
    game.set_gameplay(false)
    inv.clear()
    var action = game.interaction
    action.select(0)
    var tool := Stack.new(Ids.PICK_IRON)
    inv.slots[0] = tool
    var base: float = action._calc_time(Ids.STONE)
    var wood: float = action._calc_time(Ids.LOG_OAK)
    ui.open(ui.MODE_INVENTORY)
    ui._enchant_button.button_pressed = true
    ui._upgrade_tool("efficiency")
    check(tool.runes.is_empty() and ui._upgrades.efficiency.disabled, "sem cobre não há compra")
    inv.add_item(Ids.COPPER_INGOT, 16)
    for i in 6:
        ui._upgrades.efficiency.pressed.emit()
    check(tool.runes.get("efficiency") == 5 and inv.count_of(Ids.COPPER_INGOT) == 1, "mochila cobra 15 até V e recusa VI")
    check(is_equal_approx(base / action._calc_time(Ids.STONE),2.75) and action._calc_time(Ids.LOG_OAK) == wood,
        "Eficiência V acelera pedra em 2,75x, preserva ferramenta incorreta")
    print("MINING base=",base," efficiency=",action._calc_time(Ids.STONE))
    ui.close()
    for cmd in ["enchant @s durabilidade 3","enchant fortune 3","enchant eficiência 2","enchant unbreaking 4"]:
        Enchant.apply(game,cmd.split(" "))
    var expected := {"efficiency":5,"unbreaking":3,"fortune":3}
    check(tool.runes == expected, "comandos respeitam limites e não rebaixam")
    var copy = tool.clone()
    copy.runes.clear()
    check(tool.runes == expected, "cópia independente")
    check(inv.unpack_slot([Ids.AXE_IRON,1,100,0,"",0,0,{"fortune":3,"efficiency":2.5,"unbreaking":3}]).runes == {"unbreaking":3},
        "valores inválidos e Fortuna no machado são descartados")
    check(Tools.accepts(Ids.SHOVEL_WOOD,"efficiency") and not Tools.accepts(Ids.PICK_IRON,"sharpness"),
        "restrições por classe de ferramenta")
    var spent := Tools.wear(4000,3)
    check(spent > 800 and spent < 1200 and Tools.wear(10,0)==10, "Durabilidade III gasta cerca de 1 em 4")
    var bonus := 0
    for i in 32:
        game.world.set_block(8,111,9,Ids.COAL_ORE)
        action._break_block(Vector3i(8,111,9))
        var ore = game.drops.get_child(-1)
        bonus += int(ore.item_id == Ids.COAL and ore.count == 2)
        ore.queue_free()
    check(bonus > 0 and bonus < 32, "Fortuna atua na quebra real de minério")
    action._drop_selected(false)
    var dropped = game.drops.get_child(-1)
    check(inv.slots[0] == null and dropped.runes == expected,"Q mantém encantamentos")
    dropped._collect()
    check(inv.slots[0].runes == expected, "recolher mantém encantamentos")


func run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var isolated := profile.begins_with("/tmp/") or (OS.get_name() == "Windows" and profile.contains("/qa/perf/data-test015-") and profile.ends_with("-impulso"))
    if not isolated or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(profile + "/"):
        printerr("Use um perfil descartável.")
        quit(2)
        return
    var saves = root.get_node("SaveManager")
    var id: String = saves.create_world("QA impulso",121126,Ids.MODE_SURVIVAL,0,3)
    if not root.get_node("Game").start_world(id):
        quit(2)
        return
    await scene_changed
    game = current_scene
    var limit := Time.get_ticks_msec() + 30000
    while not game.started and Time.get_ticks_msec() < limit:
        await physics_frame
    if not game.started:
        quit(2)
        return
    inv = game.inventory
    ui = game.inv_ui
    movement()
    pick_stroke()
    enchantments()
    var serialized: Array = inv.serialize()
    game.call("_leave_to_menu")
    var until_menu := Time.get_ticks_msec() + 20000
    while (not is_instance_valid(current_scene)
            or current_scene.scene_file_path != "res://scenes/main_menu.tscn") and Time.get_ticks_msec() < until_menu:
        await process_frame
    var reopened: bool = (is_instance_valid(current_scene)
        and current_scene.scene_file_path == "res://scenes/main_menu.tscn" and root.get_node("Game").start_world(id))
    if reopened:
        var until_world := Time.get_ticks_msec() + 30000
        while (not is_instance_valid(current_scene) or not current_scene.get("started")) and Time.get_ticks_msec() < until_world:
            await process_frame
        reopened = is_instance_valid(current_scene) and current_scene.get("started") == true
    check(reopened and current_scene.inventory.serialize() == serialized,
        "mesmo mundo reabre do disco com a picareta encantada")
    if is_instance_valid(current_scene):
        current_scene.queue_free()
    await process_frame
    await process_frame
    saves.delete_world(id)
    root.get_node("Sfx").stop_playback()
    print("IMPULSO ",checks," checks, ",failures," failures")
    quit(int(failures>0))
