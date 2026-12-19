extends SceneTree
## Cliques reais de interface, sem entregar inventário ou salvar no perfil do usuário.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Slot = preload("res://scripts/ui/slot_view.gd")
var checks := 0
var failed := 0
var inventory_changes := 0
var ui: Control
var game: Node


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> bool:
    checks += 1
    failed += int(not ok)
    print("PASS " if ok else "FAIL ", message)
    return ok


func _ready_world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" \
        and bool(current_scene.get("started"))


func _move_mouse(p: Vector2) -> void:
    var e := InputEventMouseMotion.new()
    e.position = p
    e.global_position = p
    root.push_input(e, true)


func _button(button: MouseButton, p: Vector2, factor := 1.0, mask := 0) -> void:
    _move_mouse(p)
    var press := InputEventMouseButton.new()
    press.button_index = button
    press.pressed = true
    press.position = p
    press.global_position = p
    press.factor = factor
    press.button_mask = mask
    root.push_input(press, true)
    var release: InputEventMouseButton = press.duplicate()
    release.pressed = false
    root.push_input(release, true)


func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25, true, false, true).timeout
    print("INVENTÁRIO: %d/%d" % [checks - failed, checks])
    quit(int(failed != 0))


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not (profile.begins_with("/tmp/") or profile.begins_with("/workspace/scratch/")) or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp ou no workspace.")
        quit(2)
        return
    root.size = Vector2i(1280, 720)
    var saves := root.get_node("SaveManager")
    var key: String = saves.create_world("QA inventário", 1557406479, Ids.MODE_SURVIVAL, 2, 3)
    if not _check(root.get_node("Game").start_world(key), "cria mundo Sobrevivência Normal"):
        await _finish()
        return
    var until := Time.get_ticks_msec() + 30000
    while not _ready_world() and Time.get_ticks_msec() < until:
        await process_frame
    if not _check(_ready_world(), "cena de jogo pronta"):
        await _finish()
        return
    game = current_scene
    ui = game.inv_ui
    var inventory = game.inventory
    inventory.clear()
    _tap(KEY_E)
    await process_frame
    await process_frame
    _check(ui.visible,"E abre")
    inventory.slots[0] = Stack.new(Ids.STONE, 8)
    inventory.changed.emit()
    var hot = ui._views.filter(func(v): return v.index == 0)[0]
    var hover: Vector2 = hot.get_global_rect().get_center()
    _key(KEY_SHIFT,true)
    _button(MOUSE_BUTTON_LEFT,hover,1.0,MOUSE_BUTTON_MASK_LEFT)
    _key(KEY_SHIFT,false)
    await process_frame
    _check(inventory.slots[0] == null and inventory.slots[9] != null and inventory.slots[9].count == 8,"Shift+clique move pilha para mochila")
    var bag = ui._views.filter(func(v): return v.index == 9)[0]
    _move_mouse(bag.get_global_rect().get_center())
    _tap(KEY_3)
    await process_frame
    _check(inventory.slots[2] != null and inventory.slots[2].count == 8 and inventory.slots[9] == null,"3 sobre mochila move pilha à hotbar")
    _tap(KEY_E)
    await process_frame
    _check(not ui.visible,"E fecha")
    _tap(KEY_3)
    inventory.slots[inventory.OFF_HAND] = Stack.new(Ids.APPLE,1)
    inventory.changed.emit()
    _tap(KEY_F)
    _check(inventory.slots[2] != null and inventory.slots[2].id == Ids.APPLE and inventory.slots[inventory.OFF_HAND].id == Ids.STONE and game.interaction.active_hand == 0,"F troca slots mantendo mão ativa")
    _tap(KEY_F)
    _tap(KEY_K)
    _check(game.interaction.active_hand == 1 and inventory.slots[inventory.OFF_HAND].id == Ids.STONE,"K continua alternando mão ativa")
    _tap(KEY_K)
    var pixels := PackedByteArray()
    pixels.resize(49152)
    pixels.fill(85)
    var art := Marshalls.raw_to_base64(pixels.compress(FileAccess.COMPRESSION_DEFLATE))
    var shield := Stack.new(Ids.SHIELD, 1, 27, 3, art)
    inventory.slots[2] = null
    inventory.slots[inventory.OFF_HAND] = shield
    _tap(KEY_F)
    _check(inventory.slots[2] == shield and inventory.slots[inventory.OFF_HAND] == null,"F move da secundária quando a principal está vazia")
    _tap(KEY_F)
    _check(inventory.slots[2] == null and inventory.slots[inventory.OFF_HAND] == shield and shield.durability == 27 and shield.art == art and shield.protection == 3,"F volta o escudo com metadados intactos")
    game.interaction.set_active_hand(1)
    _tap(KEY_F)
    _check(inventory.slots[2] == shield and game.interaction.active_hand == 1,"F não muda a mão ativa secundária")
    game.interaction.set_active_hand(0)
    var settings = root.get_node("Settings")
    settings.rebind("camera_view", KEY_F)
    settings.load_settings()
    settings.register_inputs()
    var camera_before: int = game.player.camera_view
    _tap(KEY_F)
    _check(game.player.camera_view != camera_before and inventory.slots[2] == shield and not InputMap.action_has_event("swap_offhand_java", _physical_f()),"F gravado e recarregado torna-se só a ação remapeada")
    settings.reset_bindings()
    _tap(KEY_E)
    await process_frame
    _tap(KEY_F)
    _tap(KEY_Q)
    _check(inventory.slots[2] == shield,"inventário aberto não dispara F/Q no mundo")
    _tap(KEY_E)
    await process_frame
    inventory.slots[2] = Stack.new(Ids.STONE, 8)
    var drops = game.interaction.drops
    var before := drops.get_child_count() as int
    _tap(KEY_Q)
    var after_one := drops.get_child_count() as int
    _check(inventory.slots[2] != null and inventory.slots[2].count == 7 and after_one == before + 1 and drops.get_child(-1).count == 1,"Q gera um único drop de uma unidade")
    _tap(KEY_Q,true)
    var after_all := drops.get_child_count() as int
    _check(inventory.slots[2] == null and after_all == after_one + 1 and drops.get_child(-1).count == 7,"Ctrl+Q do evento gera um único drop com as sete restantes")
    inventory.slots[2] = Stack.new(Ids.APPLE, 2)
    inventory.slots[inventory.OFF_HAND] = Stack.new(Ids.COOKED_MEAT, 2)
    var aim: Vector3 = game.player.global_position
    aim.y = 110.001
    for x in range(floori(aim.x) - 1, floori(aim.x) + 2):
        for z in range(floori(aim.z) - 1, floori(aim.z) + 2):
            game.world.set_block(x, 109, z, Ids.STONE)
            for y in range(110, 115):
                game.world.set_block(x, y, z, Ids.AIR)
    game.player.teleport(aim)
    game.player.head.rotation.x = 1.40
    game.interaction.stats.hunger = 8.0
    for tick in range(3):
        await physics_frame
    _use(true)
    var began := false
    for tick in range(100):
        await physics_frame
        if game.interaction._eat_time >= 0.9:
            began = true
            break
    _check(began,"começou a comer sem terminar a primeira maçã (use=%s, fome=%.2f, t=%.2f)" % [Input.is_action_pressed("use"), game.interaction.stats.hunger, game.interaction._eat_time])
    _tap(KEY_F)
    for tick in range(49):
        await physics_frame
    _check(began and inventory.slots[2].id == Ids.COOKED_MEAT and inventory.slots[2].count == 2,"F não transfere o tempo de comer para a pilha nova")
    _check(game.hud._bar_holder.visible and game.hud._action_label.text == "Comendo…",
        "Legenda acompanha a nova pilha")
    _tap(KEY_1)
    _check(not game.hud._bar_holder.visible and game.interaction._eat_time == 0.0,
        "Trocar de slot interrompe a ação e esconde a barra imediatamente")
    _tap(KEY_3)
    for tick in 4:
        await physics_frame
    _check(game.hud._bar_holder.visible, "Consumo reinicia ao selecionar comida")
    game.set_gameplay(false)
    _check(not game.hud._bar_holder.visible and game.interaction._eat_sound_t == 0.0,
        "Abrir um menu interrompe a barra e o relógio de som sem esperar um tick")
    _use(false)
    await _finish()


func _key(code: Key, down: bool, ctrl := false) -> void:
    var ev := InputEventKey.new()
    ev.keycode = code
    ev.physical_keycode = code
    ev.pressed = down
    ev.ctrl_pressed = ctrl
    Input.parse_input_event(ev)
    Input.flush_buffered_events()


func _tap(code: Key, ctrl := false) -> void:
    _key(code,true,ctrl)
    _key(code,false,ctrl)


func _physical_f() -> InputEventKey:
    var event := InputEventKey.new()
    event.physical_keycode = KEY_F
    return event


func _use(down: bool) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = MOUSE_BUTTON_RIGHT
    event.pressed = down
    Input.parse_input_event(event)
    Input.flush_buffered_events()
