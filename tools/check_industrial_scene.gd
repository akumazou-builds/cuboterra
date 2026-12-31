extends SceneTree
## Exercita a cena e as entradas reais em um mundo descartável.
const Ids = preload("res://scripts/core/ids.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const BENCH := Vector3i(-1, 100, -7)
const BUTTON := Vector3i(0, 100, -7)
const PLATE := Vector3i(3, 100, -7)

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
    _aim(Vector3(cell) + Vector3(.5, .001, -1.5), Vector3(cell) + Vector3(.5, -.03, .5))
    return await _wait(func() -> bool:
        return input.target.get("pos") == cell + Vector3i.DOWN and input.target.get("normal") == Vector3i.UP)


func _finish() -> void:
    Input.action_release("crouch")
    Input.action_release("jump")
    paused = false
    root.get_node("Sfx").stop_playback()
    await create_timer(.25, true, false, true).timeout
    print("Oficina em jogo: %d verificações, %d falhas" % [passes + failures, failures])
    quit(int(failures > 0))


func _run() -> void:
    var disposable := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not (disposable.begins_with("/tmp/") or "/qa/perf/data-test015-" in disposable) or not user.begins_with(disposable + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp ou qa/perf/data-test015-.")
        quit(2)
        return
    var saves := root.get_node("SaveManager")
    var game := root.get_node("Game")
    var id: String = saves.create_world("QA Oficina", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    if not _check(not id.is_empty() and game.start_world(id), "save novo inicia pelo Game.start_world"):
        await _finish()
        return
    if not _check(await _wait(func() -> bool:
            return (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
                and bool(current_scene.get("started"))), 30000), "cena real de Sobrevivência carregou"):
        await _finish()
        return
    scene = current_scene
    world = scene.world
    player = scene.player
    input = scene.interaction
    industry = scene.industry
    inventory = scene.inventory
    if not _check(is_instance_valid(industry) and input.industrial_enabled and player.report_moved_cell,
            "oficina solo foi conectada a controles e eventos de movimento"):
        await _finish()
        return
    if not _check(await _wait(func() -> bool: return world.is_simulation_active(-4,-9) and world.is_simulation_active(5,-7)),
            "plataforma de ensaio está na região simulada"):
        await _finish()
        return
    for x in range(-4, 6):
        for z in range(-10, -4):
            if world.get_block(x, 99, z) != Ids.STONE:
                world.set_block(x, 99, z, Ids.STONE)
    _select_kit(Ids.INDUSTRIAL_BENCH)
    if not _check(await _look_at_floor(BENCH), "mira real encontra o piso da bancada"):
        await _finish()
        return
    await _click()
    if not _check(industry.kit_at(BENCH) == Ids.INDUSTRIAL_BENCH and _block(BENCH) == Ids.ENERGY_MODULE
            and inventory.get_stack(7) == null, "clique real coloca, registra e consome bancada"):
        await _finish()
        return
    await create_timer(.25).timeout
    _select_kit(Ids.INDUSTRIAL_BUTTON)
    _aim(Vector3(BENCH) + Vector3(2.7, .01, .5), Vector3(BENCH) + Vector3(.99, .5, .5))
    Input.action_press("crouch")
    if not _check(await _wait(func() -> bool:
            return input.target.get("pos") == BENCH and input.target.get("normal") == Vector3i.RIGHT),
            "mira agachada acerta lado da bancada"):
        await _finish()
        return
    await _click()
    Input.action_release("crouch")
    if not _check(industry.kit_at(BUTTON) == Ids.INDUSTRIAL_BUTTON and inventory.get_stack(7) == null
            and industry.get_row(BUTTON).get("dir") == 3 and not paused,
            "agachar com kit coloca adjacente, sem abrir menu ou ciclar energia; frente segue a mira"):
        await _finish()
        return
    _aim(Vector3(BUTTON) + Vector3(2.0, .01, .5), Vector3(BUTTON) + Vector3(.99, .5, .5))
    await _wait(func() -> bool: return input.target.get("pos") == BUTTON)
    await _click()
    _check(bool(industry.get_row(BUTTON).get("level", false)) and not paused, "botão acionou diretamente sem pausar")
    _aim(Vector3(BENCH) + Vector3(.5, .01, -1.5), Vector3(BENCH) + Vector3(.5, .5, .01))
    await _wait(func() -> bool: return input.target.get("pos") == BENCH)
    await _click()
    _check(paused and not player.input_enabled and is_instance_valid(industry.get("_panel")),
        "menu nativo da bancada pausa mundo e bloqueia comando")
    var panel: Window = industry.get("_panel")
    var take_output: Button = panel.find_child("TakeOutput", true, false)
    var row: Dictionary = industry.get_row(BENCH)
    for slot in range(inventory.SIZE):
        inventory.slots[slot] = Stack.new(Ids.STONE, 64)
    # Stone sorts before cobble: stone cannot fit, but two cobble can.
    inventory.slots[0] = Stack.new(Ids.COBBLE, 62)
    row.output[Ids.STONE] = 4
    row.output[Ids.COBBLE] = 5
    industry.call("_refresh_panel")
    _check(not take_output.disabled, "retirada disponível quando há espaço para parte de um item")
    take_output.pressed.emit()
    _check(inventory.count_of(Ids.COBBLE) == 64 and row.output.get(Ids.COBBLE) == 3
            and row.output.get(Ids.STONE) == 4, "retirada pula a pilha bloqueada e transfere só o que cabe")
    _check(take_output.disabled, "painel desabilita retirada quando nenhuma pilha cabe")
    inventory.slots[1] = null
    industry.call("_refresh_panel")
    take_output.pressed.emit()
    _check(inventory.count_of(Ids.STONE) == 34 * 64 + 4 and not row.output.has(Ids.STONE)
            and row.output.get(Ids.COBBLE) == 3, "liberar um espaço permite retirar o estoque restante por tipo")
    industry.call("_close")
    _check(not paused and player.input_enabled, "fechar menu retoma mundo e controle")
    await create_timer(.25).timeout
    _select_kit(Ids.INDUSTRIAL_PLATE)
    if not _check(await _look_at_floor(PLATE), "mira real encontra piso da placa"):
        await _finish()
        return
    await _click()
    if not _check(industry.kit_at(PLATE) == Ids.INDUSTRIAL_PLATE and _block(PLATE) == Ids.SLAB,
            "placa instala com suporte baixo sem novo byte no chunk"):
        print("Posição da placa: bloco=%d kit=%d piso=%d" % [_block(PLATE), industry.kit_at(PLATE), _block(PLATE + Vector3i.DOWN)])
        await _finish()
        return
    player.teleport(Vector3(PLATE) + Vector3(.5, 1.4, .5))
    _check(await _wait(func() -> bool: return bool(industry.get_row(PLATE).get("level", false))),
        "aterrissar na placa dispara sinal pelo movimento real")
    Input.action_press("jump")
    await physics_frame
    await physics_frame
    Input.action_release("jump")
    _check(not industry.get_row(PLATE).get("level", true), "salto desocupa placa sem polling novo")
    var saved: bool = scene.save_game()
    var entities: Dictionary = saves.load_entities(id)
    _check(saved and entities.get("industrial_workshop", {}).get("cells", []).size() == 3,
        "save real guarda três registros independentes dos IDs da grade")
    await _finish()
