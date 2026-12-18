extends SceneTree
## QA automação em cadência real. Injeta só arena, suprimentos e bateria.
## Depois do único spawn técnico: W, orientação da mira, hotbar e cliques reais.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const LEVER := Vector3i(-3, 104, -4)
const CABLE_A := Vector3i(-2, 104, -4)
const CABLE_B := Vector3i(-1, 104, -4)
const DISP := Vector3i(0, 104, -4)
const MOUTH := Vector3i(1, 104, -4)
const BATTERY := Vector3i(0, 104, -3)
var game: Node3D
var passes := 0
var failures := 0
var placed := 0
var walking := 0.0
var last_step := Vector3.ZERO
var boot_time := 0
var setup_time := 0


func _initialize() -> void:
    _run.call_deferred()


func _record(ok: bool, message: String) -> bool:
    print("PASS " if ok else "FAIL ", message)
    passes += int(ok)
    failures += int(not ok)
    return ok


func _ready_world() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.started)


func _wait(check: Callable, ms := 3000) -> bool:
    var end := Time.get_ticks_msec() + ms
    while not check.call() and Time.get_ticks_msec() < end:
        await physics_frame
    return check.call()


func _key(code: Key, down: bool) -> void:
    var input := InputEventKey.new()
    input.physical_keycode = code
    input.keycode = code
    input.pressed = down
    Input.parse_input_event(input)
    Input.flush_buffered_events()


func _tap(code: Key) -> void:
    _key(code, true)
    await physics_frame
    _key(code, false)
    await physics_frame


func _look(yaw: float, pitch: float) -> void:
    # No headless a captura de mouse é indisponível. O alvo ainda é conferido
    # pelo raycast real, mas apenas esta orientação é instrumentada.
    game.player.rotation.y = yaw
    game.player.head.rotation.x = clampf(pitch, -1.55, 1.55)


func _aim(point: Vector3) -> void:
    var d: Vector3 = point - game.player.eye_position()
    _look(atan2(-d.x, -d.z), atan2(d.y, Vector2(d.x, d.z).length()))
    await physics_frame
    await physics_frame


func _go(planar: Vector2) -> bool:
    var p := game.player as Node3D
    var end := Time.get_ticks_msec() + 5000
    _key(KEY_W, true)
    var success := false
    while Time.get_ticks_msec() < end:
        var d := planar - Vector2(p.position.x, p.position.z)
        walking += p.position.distance_to(last_step)
        last_step = p.position
        if d.length() <= .135:
            success = true
            break
        _look(atan2(-d.x, -d.y), 0.0)
        if game.stats.dead or game.player.flying or p.position.y < 103.9:
            break
        await physics_frame
    _key(KEY_W, false)
    for tick in range(4):
        await physics_frame
    walking += p.position.distance_to(last_step)
    last_step = p.position
    if not success:
        print("WALK BLOCK expected=", planar, " actual=", p.position, " mouse=", Input.mouse_mode)
    return success


func _button(button: MouseButton, at := Vector2.ZERO) -> void:
    var move := InputEventMouseMotion.new()
    move.position = at
    move.global_position = at
    root.push_input(move, true)
    var event := InputEventMouseButton.new()
    event.position = at
    event.global_position = at
    event.button_index = button
    event.pressed = true
    root.push_input(event, true)
    await physics_frame
    event = event.duplicate()
    event.pressed = false
    root.push_input(event, true)
    await physics_frame


func _install(cell: Vector3i, key: Key, id: int) -> bool:
    await _tap(key)
    await _aim(Vector3(cell) + Vector3(.5, -.04, .5))
    if game.interaction.target.get("pos") != cell + Vector3i.DOWN:
        print("TARGET MISMATCH pos=", game.player.position, " want=", cell + Vector3i.DOWN, " actual=", game.interaction.target)
        return false
    await _button(MOUSE_BUTTON_RIGHT)
    return await _wait(func() -> bool: return game.industry.kit_at(cell) == id, 650)


func _close() -> void:
    await _tap(KEY_E)


func _tap_lever() -> bool:
    await _tap(KEY_9)
    await _aim(Vector3(LEVER) + Vector3(.5, .6, .5))
    if game.interaction.target.get("pos") != LEVER:
        return false
    await _button(MOUSE_BUTTON_RIGHT)
    return game.player.input_enabled


func _finish() -> void:
    _key(KEY_W, false)
    get_tree_cleanup()
    await create_timer(.2, true, false, true).timeout
    print("MARATONA 5 OFICINA %d/%d percurso=%.2fm motor_ms=%d total_ms=%d" % [
        passes, passes + failures, walking,
        Time.get_ticks_msec() - setup_time if setup_time > 0 else 0, Time.get_ticks_msec() - boot_time])
    quit(int(failures > 0))


func get_tree_cleanup() -> void:
    paused = false
    root.get_node("Sfx").stop_playback()


func _run() -> void:
    boot_time = Time.get_ticks_msec()
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").begins_with(profile + "/"):
        quit(2)
        return
    root.size = Vector2i(1280, 720)
    Engine.max_fps = 60
    var saves := root.get_node("SaveManager")
    var manager := root.get_node("Game")
    root.get_node("Settings").surface_cache_mb = 24
    var id: String = saves.create_world("Oficina jogador 5", 1557406479, Ids.MODE_SURVIVAL, 0, 2)
    if not _record(manager.start_world(id) and await _wait(_ready_world, 30000), "inicia mundo normal da oficina"):
        await _finish()
        return
    game = current_scene
    var world: Node3D = game.world
    world.set_process(false) # Arena pronta; jogador e relógios continuam reais.
    for x in range(-7, 7):
        for z in range(-11, 1):
            world.set_block(x, 103, z, Ids.STONE)
    for at: Vector3i in [MOUTH + Vector3i.RIGHT, MOUTH + Vector3i.BACK, MOUTH + Vector3i.FORWARD]:
        world.set_block(at.x, at.y, at.z, Ids.STONE)
    world.set_block(BATTERY.x, BATTERY.y, BATTERY.z, Ids.ENERGY_MODULE)
    game.energy.cycle(BATTERY)
    game.energy.cycle(BATTERY)
    var supply: int = game.energy.add_alchemical_charge(BATTERY, 6)
    game.inventory.slots[0] = Stack.new(Ids.INDUSTRIAL_SWITCH)
    game.inventory.slots[1] = Stack.new(Ids.INDUSTRIAL_CABLE, 2)
    game.inventory.slots[2] = Stack.new(Ids.INDUSTRIAL_DISPENSER)
    game.inventory.slots[9] = Stack.new(Ids.DIRT)
    game.inventory.slots[10] = Stack.new(Ids.WATER_BUCKET)
    game.inventory.changed.emit()
    game.player.teleport(Vector3(-4.8,104.004,-7.25))
    last_step = game.player.position
    setup_time = Time.get_ticks_msec()
    print("FIXTURE piso, caixa d’água, bateria+6, kits, primeira posição e streaming parado na arena; W, hotbar e cliques reais a 60 Hz; orientação da mira instrumentada no headless")
    if not _record(await _go(Vector2(-1.88,-3.5)) and await _install(DISP, KEY_3, Ids.INDUSTRIAL_DISPENSER),
            "W até máquina e clique no piso para montar dispensador"):
        await _finish()
        return
    _record(game.industry.get_row(DISP).get("dir", -1) == 1 and supply == 6, "dispensador mira leste e a bateria é separada")
    if not _record(await _go(Vector2(-2.5,-6.2)) and await _install(LEVER, KEY_1, Ids.INDUSTRIAL_SWITCH),
            "alavanca instalada por clique no chão"):
        await _finish()
        return
    if not _record(await _go(Vector2(-1.5,-6.18)) and await _install(CABLE_A, KEY_2, Ids.INDUSTRIAL_CABLE)
            and await _go(Vector2(-.5,-6.18)) and await _install(CABLE_B, KEY_2, Ids.INDUSTRIAL_CABLE),
            "dois cabos instalados com dois cliques e caminhada entre eles"):
        await _finish()
        return
    _record(game.inventory.slots[0] == null and game.inventory.slots[1] == null and game.inventory.slots[2] == null,
        "instalação em Sobrevivência consome os três kits")
    if not _record(await _go(Vector2(.5,-6.22)), "W até frente de acesso à grade"):
        await _finish()
        return
    await _tap(KEY_9)
    await _aim(Vector3(DISP) + Vector3(.5, .5, .5))
    await _button(MOUSE_BUTTON_RIGHT)
    var ui: Control = game.inv_ui
    var grid: GridContainer = ui.find_child("DispenserGrid", true, false)
    if not _record(ui.visible and ui.mode == ui.MODE_DISPENSER and is_instance_valid(grid)
            and grid.columns == 3 and grid.get_child_count() == 9,
            "clique abre a grade 3×3 acima da mochila"):
        await _finish()
        return
    await process_frame
    await _button(MOUSE_BUTTON_LEFT, ui._views[0].get_global_rect().get_center())
    await _button(MOUSE_BUTTON_LEFT, grid.get_child(0).get_global_rect().get_center())
    await _button(MOUSE_BUTTON_LEFT, ui._views[1].get_global_rect().get_center())
    await _button(MOUSE_BUTTON_LEFT, grid.get_child(8).get_global_rect().get_center())
    var slots: Array = game.industry.get_row(DISP).slots
    if not _record(slots[0] != null and slots[0].id == Ids.DIRT and slots[8] != null and slots[8].id == Ids.WATER_BUCKET,
            "cliques guardam terra e balde em dois espaços escolhidos da grade"):
        await _finish()
        return
    await _close()
    if not _record(not ui.visible and game.player.input_enabled and await _go(Vector2(-2.5,-6.17)),
            "E fecha a grade e W volta à alavanca"):
        await _finish()
        return
    var before: int = game.drops.get_child_count()
    if not _record(await _tap_lever() and await _wait(func() -> bool: return slots[0] == null),
            "alavanca dispara pela linha, sem comando técnico"):
        await _finish()
        return
    await create_timer(.48).timeout
    _record(game.drops.get_child_count() == before+1 and game.energy.charge_at(BATTERY) == 5
        and slots[8].id == Ids.WATER_BUCKET, "nível alto não repete o pulso nem consome balde")
    _record(await _tap_lever() and await _wait(func() -> bool: return not game.industry.get_row(CABLE_B).level)
        and await _tap_lever() and await _wait(func() -> bool: return slots[8].id == Ids.BUCKET),
        "desliga e religa por clique, dispensador coloca a fonte")
    _record(world.get_block(MOUTH.x,MOUTH.y,MOUTH.z) == Ids.WATER and game.energy.charge_at(BATTERY) == 4,
        "colocou água no bloco à frente e gastou uma carga")
    _record(await _tap_lever() and await _wait(func() -> bool: return not game.industry.get_row(CABLE_B).level)
        and await _tap_lever() and await _wait(func() -> bool: return slots[8].id == Ids.WATER_BUCKET),
        "pulso seguinte enche o balde e recolhe a fonte")
    _record(world.get_block(MOUTH.x,MOUTH.y,MOUTH.z) == Ids.AIR and game.energy.charge_at(BATTERY) == 3,
        "saldo, inventário e água permanecem consistentes")
    _record(game.save_game(), "salva o circuito ativo e estoque real")
    manager.return_to_menu()
    await scene_changed
    if _record(manager.start_world(id) and await _wait(_ready_world, 30000), "reabre o mesmo mundo"):
        game = current_scene
        var again: Array = game.industry.get_row(DISP).slots
        await create_timer(.42).timeout
        _record(again[8] != null and again[8].id == Ids.WATER_BUCKET and game.energy.charge_at(BATTERY) == 3
            and game.industry.get_row(CABLE_B).level,
            "reabertura conserva o sinal alto, não dispara nem perde o balde")
    await _finish()
