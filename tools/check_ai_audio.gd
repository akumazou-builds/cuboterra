extends SceneTree
## Inspeção de rota, entradas e saída do barramento SFX em mundo descartável.
const Ids = preload("res://scripts/core/ids.gd")
var failures := 0
var g: Node
var sfx: Node
var origin: Vector3i

func _initialize() -> void:
    run.call_deferred()


func check(ok: bool, description: String) -> void:
    print("PASS " if ok else "FAIL ", description)
    failures += int(not ok)


func ticks(count: int) -> void:
    for i in range(count):
        await physics_frame


func key(code: Key, shift: bool = false) -> void:
    var event := InputEventKey.new()
    event.shift_pressed = shift
    event.keycode = code
    event.physical_keycode = code
    event.pressed = true
    root.push_input(event, true)
    event.pressed = false
    root.push_input(event, true)


func controls() -> void:
    var cell := origin + Vector3i(0, 1, -2)
    g.player.rotation.y = 0.0
    g.player.head.rotation.x = 0.0
    # Simula a primeira interação com os lingotes iniciais na mão.
    var copper: int = g.inventory.count_of(Ids.COPPER_INGOT)
    check(copper == 2 and g.inventory.get_stack(g.interaction.active_slot()).id == Ids.COPPER_INGOT,
        "lingotes de boas-vindas na mão")
    for id: int in [Ids.WORKBENCH, Ids.CHEST, Ids.FURNACE]:
        g.world.set_block(cell.x, cell.y, cell.z, id)
        await ticks(3)
        check(g.interaction.target.get("id") == id, "mira no bloco %d" % id)
        key(KEY_E)
        check(g.inv_ui.visible and g.inv_ui.mode == 0, "E abre inventário diante de %d" % id)
        key(KEY_E)
        check(not g.inv_ui.visible, "E fecha o inventário")
        await ticks(2)
        Input.action_press("use")
        await ticks(2)
        Input.action_release("use")
        var mode := 1 if id == Ids.WORKBENCH else (3 if id == Ids.CHEST else 2)
        check(g.inv_ui.visible and g.inv_ui.mode == mode, "ação do botão direito abre %d" % id)
        check(g.inventory.count_of(Ids.COPPER_INGOT) == copper and g.world.get_block(cell.x, cell.y, cell.z+1) == Ids.AIR,
            "uso do bloco %d preserva os lingotes e a mira" % id)
        if g.inv_ui.visible:
            g.inv_ui.close()
    g.world.set_block(cell.x, cell.y, cell.z, Ids.AIR)
    key(KEY_TAB)
    check(not g.inv_ui.visible, "Tab não abre o inventário")


func only_voice(actor: Node, clip: String) -> bool:
    var count := 0
    for voice in sfx._animal_emitters:
        if voice.playing and voice.get_meta("source_id", 0) == actor.get_instance_id():
            count += 1
            if voice.stream != sfx._streams[clip] or voice.global_position.distance_to(actor.position) > 0.01:
                return false
    return count == 1


func sounds() -> void:
    var clips := ["sheep", "cow", "ox", "horse", "snow", "horse", "rabbit", "deer", "bee", "ness"]
    var at := Vector3(origin) + Vector3(2.5, 0.01, -1.5)
    g.world.set_block(origin.x+2, origin.y, origin.z-2, Ids.WATER)
    for kind in range(clips.size()):
        var actor = g.mobs.spawn_animal(kind, at)
        actor.call_nearby()
        actor.hurt(1.0, at - Vector3.RIGHT)
        actor.call_nearby()
        check(only_voice(actor, "hurt_" + clips[kind]), "uma reação espacial para o tipo %d" % kind)
        g.mobs.animals.erase(actor)
        actor.queue_free()
    g.world.set_block(origin.x+2, origin.y, origin.z-2, Ids.AIR)
    var zombie = load("res://scripts/systems/mob.gd").new()
    g.mobs.add_child(zombie)
    zombie.position = at
    zombie.setup(g.mobs, g.world, g.player, 1.0)
    zombie.hurt(1.0, g.player.position)
    check(only_voice(zombie, "mob_hurt"), "dano de zumbi com emissores ocupados")
    zombie.hurt(20.0, g.player.position)
    check(only_voice(zombie, "mob_die"), "golpe fatal toca somente a morte")
    await ticks(3)
    for voice in sfx._animal_emitters:
        voice.stop()
    await create_timer(0.25).timeout
    var bus := AudioServer.get_bus_index("SFX")
    var capture := AudioEffectCapture.new()
    capture.buffer_length = 0.6
    AudioServer.add_bus_effect(bus, capture)
    var sheep = g.mobs.spawn_animal(0, g.player.position + Vector3.FORWARD * 2.5)
    g.player.head.rotation.x = -0.35
    var health: float = sheep.hp
    Input.action_press("attack")
    await ticks(2)
    Input.action_release("attack")
    g.player.head.rotation.x = 0.0
    check(sheep.hp < health and sfx._players.any(func(v): return v.playing and v.stream == sfx._streams.hurt_sheep),
        "ataque do jogador causa dano e dispara a voz da ovelha")
    await create_timer(0.35).timeout
    var peak := 0.0
    for frame in capture.get_buffer(capture.get_frames_available()):
        peak = maxf(peak, maxf(absf(frame.x), absf(frame.y)))
    AudioServer.remove_bus_effect(bus, 0)
    check(peak > 0.005 and peak < 1.0, "pico PCM no SFX da ovelha %.4f" % peak)


func player_strikes() -> void:
    var clips := ["sheep", "cow", "ox", "horse", "snow", "horse", "rabbit", "deer", "bee", "ness"]
    var at := Vector3(origin) + Vector3(5.5, 0.002, 3.5)
    g.player.teleport(at + Vector3.BACK * 2.6)
    await ticks(3)
    for kind in range(clips.size()):
        if kind == 9:
            g.world.set_block(origin.x+5, origin.y, origin.z+3, Ids.WATER)
        var actor = g.mobs.spawn_animal(kind, at)
        if actor == null:
            check(false, "criação do tipo %d" % kind)
            continue
        var health: float = actor.hp
        g.player.head.rotation.x = atan2(actor.body.height * 0.52 - 1.62, 2.6)
        g.interaction._attack_ready_at[0] = 0
        var click := InputEventMouseButton.new()
        click.button_index = MOUSE_BUTTON_LEFT
        click.pressed = true
        root.push_input(click, true)
        click.pressed = false
        root.push_input(click, true)
        await ticks(2)
        var clip: String = "hurt_" + clips[kind]
        check(actor.hp < health and sfx._players.any(func(v): return v.playing and v.stream == sfx._streams[clip]),
            "clique curto, dano e voz de %s" % clips[kind])
        if kind == 3:
            await ticks(45)
            check(actor.position.distance_to(at) > 2.0, "cavalo corre após clique esquerdo")
        g.mobs.animals.erase(actor)
        actor.queue_free()
        await ticks(2)
    g.world.set_block(origin.x+5, origin.y, origin.z+3, Ids.AIR)
    g.player.head.rotation.x = 0.0


func escape_wall() -> void:
    var start := Vector3(origin) + Vector3(-3.5, 0.002, 0.5)
    for z in range(-10, 11):
        for y in range(4):
            g.world.set_block(origin.x - 2, origin.y + y, origin.z + z, Ids.STONE)
    for kind in [1, 3]:
        var animal = g.mobs.spawn_animal(kind, start)
        animal.hurt(1.0, start - Vector3.RIGHT)
        var safe := true
        for i in range(125):
            await physics_frame
            safe = safe and animal.position.y >= origin.y - 0.01 and animal.position.x < origin.x - 2
        check(safe and absf(animal.position.z - start.z) > 3.0, "fuga lateral diante do muro, tipo %d" % kind)
        g.mobs.animals.erase(animal)
        animal.queue_free()


func use_item() -> void:
    Input.action_press("use")
    await ticks(2)
    Input.action_release("use")
    await ticks(2)


func riding() -> void:
    var stack = load("res://scripts/player/item_stack.gd")
    var start := Vector3(origin) + Vector3(4.5, 0.002, 3.5)
    g.player.teleport(start + Vector3.BACK * 2.4)
    g.player.rotation.y = 0.0
    g.player.head.rotation.x = 0.0
    var horse = g.mobs.spawn_animal(3, start, {"speed": 8.0})
    g.inventory.slots[0] = stack.new(Ids.SADDLE, 1)
    g.interaction.select(0)
    await ticks(3)
    await use_item()
    check(horse.saddle and horse._visual.has_node("Sela") and g.inventory.slots[0] == null, "equipar consome uma sela e cria o modelo")
    await use_item()
    check(g.player.mount == horse, "montar pelo botão direito")
    if g.player.mount != horse:
        return
    key(KEY_TAB)
    check(not g.inv_ui.visible, "Tab não abre inventário montado")
    g.inventory.slots[9] = stack.new(Ids.ARMOR_FIRST, 1, 17, 2)
    key(KEY_E)
    var ui = g.inv_ui
    check(ui.visible and ui.mode == ui.MODE_MOUNT and ui._views.size() == 41 and ui._extra_views.size() == 9,
        "E mostra mochila e alforjes juntos")
    if ui._extra_views.size() != 9:
        return
    ui._on_slot_pressed(ui._views[0], MOUSE_BUTTON_LEFT)
    ui._on_slot_pressed(ui._extra_views[0], MOUSE_BUTTON_LEFT)
    check(g.inventory.slots[9] == null and horse.cargo[0] != null, "transferência para o cavalo")
    key(KEY_E)
    check(not ui.visible and g.player.mount == horse, "fechar mantém o jogador montado")
    Input.action_press("move_left")
    await ticks(19)
    Input.action_release("move_left")
    await ticks(15)
    var left: float = horse.position.x
    check(left < start.x - 1.0 and absf(horse.position.z - start.z) < 0.05, "A desloca para a esquerda")
    Input.action_press("move_right")
    await ticks(19)
    Input.action_release("move_right")
    await ticks(15)
    check(horse.position.x > left + 1.0 and absf(horse.rotation.y) < 0.05, "D desloca sem girar")
    for x in range(2, 8):
        for z in range(-6, 2):
            g.world.set_block(origin.x+x, origin.y, origin.z+z, Ids.STONE)
        g.world.set_block(origin.x+x, origin.y+4, origin.z+1, Ids.STONE)
    Input.action_press("move_forward")
    await ticks(30)
    check(horse.position.z > origin.z+2.48 and horse.position.y < origin.y+0.1, "teto baixo protege o cavaleiro")
    for x in range(2, 8):
        g.world.set_block(origin.x+x, origin.y+4, origin.z+1, Ids.AIR)
    await ticks(26)
    Input.action_release("move_forward")
    await ticks(15)
    check(horse.position.y > origin.y+0.99 and horse.position.z < origin.z+1, "sobe um bloco sem pular")
    key(KEY_SHIFT)
    check(g.player.mount == null, "Shift desmonta")
    var world_id: String = g.world_id
    g.save_game()
    root.get_node("Game").start_world(world_id)
    await scene_changed
    g = current_scene
    while not g.started:
        await physics_frame
    # A população é restaurada por temporizador (0,4 s) após ativar os chunks.
    for frame in range(180):
        if g.mobs.animals.any(func(a): return a.kind == 3 and a.saddle and a.cargo[0] != null):
            break
        await physics_frame
    var restored := false
    for animal in g.mobs.animals:
        if animal.kind == 3 and animal.saddle and animal.cargo[0] != null:
            var item = animal.cargo[0]
            restored = animal._visual.has_node("Sela") and item.id == Ids.ARMOR_FIRST and item.durability == 17 and item.protection == 2
            animal.hurt(100.0, animal.position)
            var dropped := 0
            for drop in g.drops.get_children():
                if drop.item_id == Ids.ARMOR_FIRST and drop.protection == 2 and drop.durability == 17:
                    dropped += 1
            check(dropped == 1, "queda única da carga com atributos")
            break
    check(restored, "sela e atributos da carga após reabrir o mundo")


func switch_hands() -> void:
    var stack = load("res://scripts/player/item_stack.gd")
    var inv = g.inventory
    var action = g.interaction
    var slot: int = action.selected
    var original = inv.slots[slot]
    var left = inv.slots[inv.OFF_HAND]
    var blocks = stack.new(Ids.STONE, 12)
    var armor = stack.new(Ids.ARMOR_FIRST, 1, 17, 2)
    inv.slots[slot] = blocks
    inv.slots[inv.OFF_HAND] = null
    inv.changed.emit()
    key(KEY_K)
    check(action.active_slot() == inv.OFF_HAND and inv.slots[slot] == null and inv.slots[inv.OFF_HAND] == blocks,
        "K leva a pilha inteira à mão esquerda")
    check(g.player.active_left and g.player._left_view_item.mesh != null and g.player._left_world_item.mesh != null and g.player._held_world.mesh == null,
        "item na esquerda nas duas câmeras")
    inv.consume_from_slot(action.active_slot(), 1)
    key(KEY_K)
    check(inv.slots[slot] == blocks and blocks.count == 11 and inv.slots[inv.OFF_HAND] == null, "K devolve o saldo à direita")
    inv.slots[inv.OFF_HAND] = armor
    key(KEY_K)
    check(inv.slots[slot] == armor and inv.slots[inv.OFF_HAND] == blocks and armor.durability == 17 and armor.protection == 2,
        "mãos ocupadas trocam pilhas sem perder atributos")
    action.set_active_hand(1)
    check(inv.slots[inv.OFF_HAND] == blocks, "restaurar mão ativa não transfere novamente")
    key(KEY_K)
    key(KEY_K, true)
    check(action.active_slot() == inv.OFF_HAND and inv.slots[slot] == blocks and inv.slots[inv.OFF_HAND] == armor,
        "Shift + K muda apenas a mão ativa")
    key(KEY_K, true)
    var player = g.player
    var right_pose: Vector3 = player._held_first_person.position
    inv.slots[inv.OFF_HAND] = null
    inv.changed.emit()
    key(KEY_K)
    check(player._left_view_item.position.is_equal_approx(right_pose), "bloco na mesma altura nas duas mãos")
    inv.slots[inv.OFF_HAND] = null
    inv.slots[slot] = stack.new(Ids.SWORD_IRON, 1, 42)
    inv.changed.emit()
    key(KEY_K)
    check(action.active_slot() == slot and inv.slots[slot].durability == 42 and inv.slots[inv.OFF_HAND] == null,
        "K com mão ativa vazia preserva ferramenta na outra mão")
    key(KEY_E)
    var preview = g.inv_ui._preview
    check(preview._hands[0].mesh == player._held_world.mesh and preview._hands[1].mesh == null,
        "retrato 3D acompanha a mão equipada")
    var model = preview.model
    var pointer: Vector2 = preview.global_position + Vector2(450,350)
    preview.follow(pointer)
    check(preview.face.rotation.y > .1 and preview.face.rotation.x < 0, "rosto acompanha cursor")
    preview.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
    preview.follow(pointer)
    check(preview.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "cursor parado não redesenha prévia")
    var angle: float = model.rotation.y
    var motion := InputEventMouseMotion.new()
    motion.button_mask = MOUSE_BUTTON_MASK_LEFT
    motion.relative = Vector2(20, 0)
    preview._gui_input(motion)
    check(angle != model.rotation.y, "arraste gira o retrato")
    preview.viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
    inv.changed.emit()
    check(preview.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "sem redesenho com equipamento igual")
    inv.slots[inv.OFF_HAND] = blocks
    inv.changed.emit()
    check(preview._hands[1].mesh != null and preview.viewport.render_target_update_mode == SubViewport.UPDATE_ONCE,
        "equipar na esquerda solicita um quadro")
    key(KEY_E)
    check(preview.viewport.render_target_update_mode == SubViewport.UPDATE_DISABLED, "retrato suspenso ao fechar")
    key(KEY_E)
    check(preview.model == model, "reutiliza modelo ao reabrir")
    key(KEY_E)
    inv.slots[slot] = original
    inv.slots[inv.OFF_HAND] = left
    inv.changed.emit()


func view_motion() -> void:
    var player = g.player
    var settings = root.get_node("Settings")
    var previous: float = settings.view_motion
    var velocity: Vector3 = player.velocity
    var floor_state: bool = player.body.on_floor
    var eye: Vector3 = player.eye_position()
    player.body.on_floor = true
    player.velocity = Vector3.RIGHT * player.WALK_SPEED
    settings.view_motion = 100.0
    player._process(0.15)
    check(absf(player.camera.rotation.z) > 0.001 and player.eye_position() == eye, "passo preserva a origem da mira")
    player.cycle_camera()
    check(is_zero_approx(player.camera.rotation.z), "câmera externa sem inclinação")
    player.cycle_camera()
    player.cycle_camera()
    settings.view_motion = 0.0
    player._process(0.15)
    check(is_zero_approx(player.camera.rotation.z), "balanço desativado")
    settings.view_motion = previous
    player.body.on_floor = floor_state
    player.velocity = velocity


func shift_items() -> void:
    var stack = load("res://scripts/player/item_stack.gd")
    var inv = g.inventory
    var ui = g.inv_ui
    var old: Array = inv.slots.duplicate()
    inv.slots.fill(null)
    var armor = stack.new(Ids.ARMOR_FIRST, 1, 17, 2)
    inv.slots[8] = armor
    key(KEY_E)
    var shift := InputEventKey.new()
    shift.keycode = KEY_SHIFT
    shift.physical_keycode = KEY_SHIFT
    shift.pressed = true
    Input.parse_input_event(shift)
    Input.flush_buffered_events()
    ui._on_slot_pressed(ui._views.back(), MOUSE_BUTTON_LEFT)
    check(inv.slots[9] == armor and inv.slots[8] == null and ui.cursor == null, "Shift da posição 9 para a mochila")
    ui._on_slot_pressed(ui._views[0], MOUSE_BUTTON_LEFT)
    check(inv.slots[0] == armor and inv.slots[9] == null and armor.protection == 2, "Shift devolve à barra sem perder atributos")
    shift = shift.duplicate()
    shift.pressed = false
    Input.parse_input_event(shift)
    Input.flush_buffered_events()
    for i in range(1, 9):
        inv.slots[i] = stack.new(Ids.STONE, 64)
    inv.slots[8].count = 62
    inv.slots[35] = stack.new(Ids.STONE, 7)
    check(ui._shift_stack(35) and inv.slots[8].count == 64 and inv.slots[35].count == 5, "só transfere o que cabe")
    check(not ui._shift_stack(35) and inv.slots[35].count == 5, "barra cheia mantém a pilha")
    ui.close()
    inv.slots.assign(old)
    inv.changed.emit()


func run() -> void:
    seed(121126)
    change_scene_to_file("res://scenes/main_menu.tscn")
    await scene_changed
    current_scene._seed_random.button_pressed = false
    current_scene._seed_edit.text = "121126"
    current_scene._on_create_confirm()
    await scene_changed
    g = current_scene
    sfx = root.get_node("Sfx")
    while not g.started:
        await physics_frame
    origin = Vector3i(floori(g.player.position.x), 112, floori(g.player.position.z))
    for x in range(-10, 11):
        for z in range(-10, 11):
            g.world.set_block(origin.x+x, origin.y-1, origin.z+z, Ids.STONE)
    g.player.teleport(Vector3(origin) + Vector3(0.5, 0.01, 0.5))
    await controls()
    switch_hands()
    view_motion()
    shift_items()
    await sounds()
    await player_strikes()
    await escape_wall()
    await riding()
    print("AI_AUDIO failures=", failures)
    var world_id: String = g.world_id
    g.queue_free()
    await process_frame
    await process_frame
    root.get_node("SaveManager").delete_world(world_id)
    sfx.stop_playback()
    await create_timer(0.16).timeout
    quit(int(failures > 0))
