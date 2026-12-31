extends SceneTree
## Usa Game.start_world, mira e cliques de jogo em um mundo descartável.
## Plataforma e circuitos herdados são injetados sem metadados de montagem;
## confira o fluxo de itens novos por clique em check_energy_parts_interaction.gd.
const Ids = preload("res://scripts/core/ids.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const VERSION_FIXTURE := 1
const SOURCE := Vector3i(-2, 100, -7)
const WIRE := Vector3i(-1, 100, -7)
const BANK := Vector3i(0, 100, -7)
const LIGHT := Vector3i(1, 100, -7)
const ISOLATED := Vector3i(4, 100, -7)
const MODULES := [SOURCE, WIRE, BANK, LIGHT, ISOLATED]

var checks := 0
var failures := 0
var saves: Node
var manager: Node
var world_scene: Node
var energy: Node
var voxel: Node
var player: Node3D
var interaction: Node
var inventory
var id: String


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    checks += 1
    failures += int(not ok)
    return ok


func _wait(pred: Callable, timeout_ms := 5000) -> bool:
    var deadline := Time.get_ticks_msec() + timeout_ms
    while Time.get_ticks_msec() < deadline:
        if pred.call():
            return true
        await physics_frame
    return pred.call()


func _block(p: Vector3i) -> int:
    return voxel.get_block(p.x, p.y, p.z)


func _loaded() -> bool:
    return (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
        and bool(current_scene.get("started")))


func _menu_open() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/main_menu.tscn"


func _bind_scene() -> bool:
    if not await _wait(_loaded, 22000):
        return _check(false, "mundo solo carregou")
    world_scene = current_scene
    energy = world_scene.get("energy")
    voxel = world_scene.get("world")
    player = world_scene.get("player")
    interaction = world_scene.get("interaction")
    inventory = world_scene.get("inventory")
    return _check(is_instance_valid(energy) and not manager.lan_active() and interaction.energy_controls_enabled,
        "mundo solo abriu com rede de energia e configuração pela mira")


func _setup_stage() -> bool:
    if not await _wait(func() -> bool: return voxel.is_simulation_active(-4, -9) and voxel.is_simulation_active(6, -7)):
        return false
    for x in range(-4, 7):
        for z in range(-10, -4):
            if not voxel.set_block(x, 99, z, Ids.STONE):
                return false
    for p: Vector3i in MODULES:
        if _block(p) != Ids.AIR:
            return false
    return true


func _look_at(p: Vector3i) -> void:
    player.teleport(Vector3(float(p.x) + 0.5, float(p.y) + 0.001, float(p.z) - 1.5))
    var center := Vector3(p) + Vector3.ONE * 0.5
    var offset: Vector3 = center - player.eye_position()
    player.rotation.y = atan2(-offset.x, -offset.z)
    player.get("head").rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())


func _target(p: Vector3i) -> bool:
    return interaction.get("target").get("pos") == p


func _mouse(button: MouseButton, pressed: bool) -> void:
    var event := InputEventMouseButton.new()
    event.button_index = button
    event.pressed = pressed
    Input.parse_input_event(event)


func _right_click() -> void:
    _mouse(MOUSE_BUTTON_RIGHT, true)
    for frame in range(3):
        await physics_frame
    _mouse(MOUSE_BUTTON_RIGHT, false)
    await physics_frame


func _place(p: Vector3i) -> bool:
    var floor_cell := p + Vector3i.DOWN
    # Fica sobre a plataforma, mirando um cubo abaixo do local de instalação.
    player.teleport(Vector3(float(p.x) + 0.5, float(p.y) + 0.001, float(p.z) - 1.5))
    var point := Vector3(p) + Vector3(0.5, -0.03, 0.5)
    var offset: Vector3 = point - player.eye_position()
    player.rotation.y = atan2(-offset.x, -offset.z)
    player.get("head").rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())
    var top_face := func() -> bool:
        return _target(floor_cell) and interaction.get("target").get("normal") == Vector3i.UP
    if not await _wait(top_face, 800):
        return false
    await _right_click()
    return await _wait(func() -> bool: return _block(p) == Ids.ENERGY_MODULE, 900)


func _set_role(p: Vector3i, role: int) -> bool:
    _look_at(p)
    if not await _wait(func() -> bool: return _target(p), 1200):
        return false
    for press in range(4):
        if energy.role_at(p) == role:
            return true
        await _right_click()
    return energy.role_at(p) == role


func _break(p: Vector3i) -> bool:
    _look_at(p)
    if not await _wait(func() -> bool: return _target(p), 1200):
        return false
    _mouse(MOUSE_BUTTON_LEFT, true)
    var gone := await _wait(func() -> bool: return _block(p) == Ids.AIR, 5500)
    _mouse(MOUSE_BUTTON_LEFT, false)
    return gone


func _build_circuit() -> bool:
    if not _check(await _setup_stage(), "plataforma de ensaio cruza dois chunks carregados"):
        return false
    interaction.set_active_hand(0)
    interaction.select(0)
    inventory.slots[0] = Stack.new(Ids.ENERGY_MODULE, 64)
    inventory.slots[1] = null
    inventory.slots[3] = Stack.new(Ids.PICK_IRON, 1)
    inventory.changed.emit()
    for p: Vector3i in MODULES:
        if not _check(voxel.set_block(p.x, p.y, p.z, Ids.ENERGY_MODULE), "módulo legado preparado em %s" % str(p)):
            return false
        # A interação tem sua latência normal de colocação.
        await create_timer(0.24).timeout
    interaction.select(1)
    if not _check(await _set_role(BANK, Grid.BATTERY) and await _set_role(LIGHT, Grid.LAMP)
            and await _set_role(ISOLATED, Grid.LAMP), "mão vazia e mira configuram bateria e duas lâmpadas"):
        return false
    if not _check(_block(LIGHT) == Ids.ENERGY_MODULE and energy.charge_at(BANK) == 0,
            "sem gerador, lâmpada e bateria começam desligada/vazia"):
        return false
    if not _check(await _set_role(SOURCE, Grid.GENERATOR), "clique direito configura gerador"):
        return false
    if not _check(await _wait(func() -> bool: return _block(LIGHT) == Ids.ENERGY_LIT, 1200)
            and _block(ISOLATED) == Ids.ENERGY_MODULE,
            "gerador acende o circuito através da divisa sem alimentar a lâmpada solta"):
        return false
    if not _check(await _wait(func() -> bool: return energy.charge_at(BANK) == 2, 2500),
            "primeiro tick real guarda só 2, descontando 1 da lâmpada"):
        return false
    return _check(await _wait(func() -> bool: return energy.charge_at(BANK) == 12, 9000)
        and _block(LIGHT) == Ids.ENERGY_LIT, "bateria carrega até 12 mantendo a lâmpada acesa")


func _save_and_reopen() -> bool:
    world_scene.call("_leave_to_menu")
    if not _check(await _wait(_menu_open),
            "saída normal grava e devolve ao menu"):
        return false
    var saved: Dictionary = saves.load_entities(id).get("energy_grid", {})
    if not _check(int(saved.get("version", -1)) == VERSION_FIXTURE and saved.get("nodes", []).size() == MODULES.size(),
            "entities.json v1 contém as cinco configurações de energia"):
        return false
    if not _check(manager.start_world(id), "mesmo mundo abre do disco novamente") or not await _bind_scene():
        return false
    if not _check(await _wait(func() -> bool: return energy.role_at(BANK) == Grid.BATTERY)
            and energy.charge_at(BANK) == 12 and energy.role_at(WIRE) == Grid.WIRE
            and energy.role_at(SOURCE) == Grid.GENERATOR and energy.role_at(LIGHT) == Grid.LAMP,
            "tipos de módulo e carga 12 retornam do disco"):
        return false
    return _check(await _wait(func() -> bool: return _block(LIGHT) == Ids.ENERGY_LIT)
        and _block(ISOLATED) == Ids.ENERGY_MODULE, "lâmpada certa acende de novo após recarregar os chunks")


func _cut_and_discharge() -> bool:
    interaction.set_active_hand(0)
    inventory.slots[2] = Stack.new(Ids.COPPER_INGOT,1)
    inventory.changed.emit()
    interaction.select(2)
    if not _check(await _set_role(WIRE,Grid.WIRE),"mira no condutor do circuito"):
        return false
    await _right_click()
    if not _check(not energy.save_state().open.is_empty() and inventory.slots[2].count==1
            and await _wait(func() -> bool: return energy.charge_at(BANK)<12,2700),
            "lingote abre o condutor sem gastar cobre, bateria paga a carga"):
        return false
    await _right_click()
    if not _check(energy.save_state().open.is_empty() and await _wait(func() -> bool: return energy.charge_at(BANK)==12,2700),
            "segundo uso religa o circuito e carrega a bateria"):
        return false
    interaction.select(3)
    if not _check(await _break(WIRE) and energy.role_at(WIRE) == -1,
            "clique esquerdo quebra o fio e remove seu registro ativo"):
        return false
    if not _check(await _wait(func() -> bool: return energy.charge_at(BANK) < 12 and _block(LIGHT) == Ids.ENERGY_LIT, 2600)
            and _block(ISOLATED) == Ids.ENERGY_MODULE,
            "bateria entrega energia à lâmpada após o corte, sem cruzar a separação"):
        return false
    var old_scale := Engine.time_scale
    Engine.time_scale = 4.0
    var empty := await _wait(func() -> bool: return energy.charge_at(BANK) == 0 and _block(LIGHT) == Ids.ENERGY_MODULE, 9000)
    Engine.time_scale = old_scale
    interaction.select(1)
    return _check(empty, "timer do circuito descarrega a bateria e apaga a lâmpada")


func _alchemy() -> bool:
    if not _check(await _set_role(ISOLATED, Grid.BATTERY) and energy.charge_at(ISOLATED) == 0,
            "muda a lâmpada solta para bateria vazia sem conexão"):
        return false
    inventory.slots[1] = Stack.new(Ids.PHILOSOPHER_STONE, 1)
    inventory.slots[2] = Stack.new(Ids.COAL, 3)
    inventory.changed.emit()
    _look_at(ISOLATED)
    if not await _wait(func() -> bool: return _target(ISOLATED), 1200):
        return _check(false, "bateria selecionada com Pedra Filosofal")
    await _right_click()
    if not _check(energy.charge_at(ISOLATED) == 6 and inventory.count_of(Ids.COAL) == 2
            and inventory.count_of(Ids.PHILOSOPHER_STONE) == 1,
            "Pedra Filosofal reutilizável troca um carvão por seis de carga"):
        return false
    await _right_click()
    if not _check(energy.charge_at(ISOLATED) == 12 and inventory.count_of(Ids.COAL) == 1,
            "segunda reação respeita o teto de 12"):
        return false
    await _right_click()
    return _check(energy.charge_at(ISOLATED) == 12 and inventory.count_of(Ids.COAL) == 1
        and inventory.count_of(Ids.PHILOSOPHER_STONE) == 1, "bateria cheia não gasta carvão nem catalisador")


func _run() -> void:
    var disposable := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var userdata := ProjectSettings.globalize_path("user://").simplify_path()
    if not (disposable.begins_with("/tmp/") or "/qa/perf/data-test015-" in disposable) or not userdata.begins_with(disposable + "/"):
        printerr("Use XDG_DATA_HOME descartável em /tmp ou qa/perf/data-test015-.")
        quit(2)
        return
    saves = root.get_node("SaveManager")
    manager = root.get_node("Game")
    id = saves.create_world("QA Energia 0.1.3.7", 1557406479, Ids.MODE_SURVIVAL, 0, 3)
    var passed := _check(not id.is_empty() and manager.start_world(id), "mundo pacífico descartável iniciou")
    if passed:
        passed = await _bind_scene() and await _build_circuit() and await _save_and_reopen() \
            and await _cut_and_discharge() and await _alchemy()
    if passed:
        world_scene.call("_leave_to_menu")
        passed = _check(await _wait(_menu_open),
            "fecha preservando o estado final sem conversão de save")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.30, true, false, true).timeout
    print("Energia em jogo: %d verificações, %d falhas" % [checks, failures])
    quit(int(not passed))
