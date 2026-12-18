extends SceneTree
## Exercita o cabo sobre pisos no mundo real e o clique da alavanca.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const LEVER := Vector3i(-5, 100, -8)
const STRAIGHT := Vector3i(-4, 100, -8)
const WEST := Vector3i(-6, 100, -8)
const TURN := Vector3i(-4, 100, -7)
const UPPER := Vector3i(-3, 101, -7)
const END := Vector3i(-2, 101, -7)
var scene: Node
var world: Node
var player: CharacterBody3D
var input: Node
var industry: Node
var inventory
var passes := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, title: String) -> bool:
    print("PASS " if ok else "FAIL ", title)
    passes += int(ok)
    failures += int(not ok)
    return ok


func _wait(pred: Callable, timeout_ms := 3200) -> bool:
    var end := Time.get_ticks_msec() + timeout_ms
    while Time.get_ticks_msec() < end:
        if pred.call():
            return true
        await process_frame
    return pred.call()


func _block(cell: Vector3i) -> int:
    return world.get_block(cell.x, cell.y, cell.z)


func _aim(at: Vector3, point: Vector3) -> void:
    player.teleport(at)
    var offset: Vector3 = point - player.eye_position()
    player.rotation.y = atan2(-offset.x, -offset.z)
    player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())


func _mouse(pressed: bool) -> void:
    var e := InputEventMouseButton.new()
    e.button_index = MOUSE_BUTTON_RIGHT
    e.pressed = pressed
    Input.parse_input_event(e)
    Input.flush_buffered_events()


func _click() -> void:
    _mouse(true)
    for i in range(3):
        await physics_frame
    _mouse(false)
    await physics_frame


func _select_kit(id: int) -> void:
    inventory.slots[7] = Stack.new(id, 1)
    inventory.changed.emit()
    input.select(7)


func _look_at_floor(cell: Vector3i) -> bool:
    var center := Vector3(cell) + Vector3(.5, 0, .5)
    for offset: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.RIGHT, Vector3.LEFT]:
        _aim(center + offset * 1.85 + Vector3.UP*.025, center - Vector3.UP*.03)
        if await _wait(func() -> bool:
            return input.target.get("pos") == cell + Vector3i.DOWN and input.target.get("normal") == Vector3i.UP, 135):
            return true
    return false


func _finish() -> void:
    Input.action_release("crouch")
    Input.action_release("jump")
    paused = false
    root.get_node("Sfx").stop_playback()
    await create_timer(.25, true, false, true).timeout
    print("Circuito no piso: %d verificações, %d falhas" % [passes + failures, failures])
    quit(int(failures > 0))



func _opened() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.get("started"))


func _bind_scene() -> void:
    scene = current_scene
    world = scene.world
    player = scene.player
    input = scene.interaction
    industry = scene.industry
    inventory = scene.inventory


func _wire_at(cell: Vector3i, kit: int) -> bool:
    await create_timer(.22).timeout
    _select_kit(kit)
    if not await _look_at_floor(cell):
        print("Mira em ", input.target, " em vez de ", cell + Vector3i.DOWN, " de ", player.position)
        return false
    await _click()
    if industry.kit_at(cell) != kit or inventory.get_stack(7) != null:
        print("Falha de colocação: ", input.target, " -> ", _block(cell), " / ID ", industry.kit_at(cell))
    return industry.kit_at(cell) == kit and inventory.get_stack(7) == null


func _level(cell: Vector3i) -> bool:
    return bool(industry.get_row(cell).get("level", false))


func _toggle() -> bool:
    await create_timer(.2).timeout
    input.select(7)
    _aim(Vector3(LEVER) + Vector3(.5, .001, -1.5), Vector3(LEVER) + Vector3(.5, .5, .5))
    if not await _wait(func() -> bool: return input.target.get("pos") == LEVER):
        return false
    await _click()
    return not paused and player.input_enabled


func _run() -> void:
    var disposable := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not disposable.begins_with("/tmp/") or not user.begins_with(disposable + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp.")
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var game := root.get_node("Game")
    var id: String = saves.create_world("QA sinal no chão", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if not _check(game.start_world(id) and await _wait(_opened, 30000), "cena real carregada"):
        await _finish()
        return
    _bind_scene()
    for x in range(-8, 1):
        for z in range(-12, -4):
            world.set_block(x, 99, z, Ids.STONE)
    world.set_block(UPPER.x, 100, UPPER.z, Ids.STONE)
    world.set_block(END.x, 100, END.z, Ids.STONE)
    if not _check(await _wire_at(LEVER, Ids.INDUSTRIAL_SWITCH), "clique instala alavanca no chão"):
        await _finish()
        return
    var facing: int = industry.get_row(LEVER).get("dir", -1)
    _check(facing in [0, 2], "alavanca aponta para norte/sul, mas o circuito fica ao leste/oeste")
    for cell: Vector3i in [WEST, STRAIGHT, TURN, UPPER, END]:
        if not _check(await _wire_at(cell, Ids.INDUSTRIAL_CABLE), "clique instala cabo no piso %s" % str(cell)):
            await _finish()
            return
    await create_timer(.22).timeout
    _check(await _toggle() and await _wait(func() -> bool: return _level(WEST) and _level(END)), "clique da alavanca alimenta dois lados e alcança o cabo depois da curva e do degrau")
    var ceiling := TURN + Vector3i.UP
    world.set_block(ceiling.x, ceiling.y, ceiling.z, Ids.STONE)
    _check(await _wait(func() -> bool: return _level(TURN) and not _level(UPPER) and not _level(END)), "teto fecha a subida sem desligar o cabo de baixo")
    world.set_block(ceiling.x, ceiling.y, ceiling.z, Ids.AIR)
    _check(await _wait(func() -> bool: return _level(END)), "retirar teto restabelece conexão sem religar a alavanca")
    _check(await _toggle() and await _wait(func() -> bool: return not _level(WEST) and not _level(END)), "desligar alavanca apaga cabo de ambos os lados")
    _check(await _toggle() and await _wait(func() -> bool: return _level(END)), "religa a rede antes de salvar")
    _check(scene.save_game(), "grava rede ligada na cena real")
    game.return_to_menu()
    await scene_changed
    if _check(game.start_world(id) and await _wait(_opened, 30000), "save reaberto"):
        _bind_scene()
        _check(await _wait(func() -> bool: return _level(LEVER) and _level(WEST) and _level(END)), "a topologia e o nível voltam depois de recarregar")
    await _finish()
