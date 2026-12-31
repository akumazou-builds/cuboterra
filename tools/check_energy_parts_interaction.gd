extends SceneTree
## Usa Game.start_world, mira e cliques de jogo em um mundo descartável.
## Somente a plataforma de ensaio e as pilhas iniciais são injetadas.
const Ids = preload("res://scripts/core/ids.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const VERSION_FIXTURE := 1
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")
const Held = preload("res://scripts/player/held_consumables.gd")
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
    for entry: Array in [[SOURCE, Ids.WIND_GENERATOR], [WIRE, Ids.ENERGY_MODULE], [BANK, Ids.ENERGY_MODULE], [LIGHT, Ids.ELECTRIC_LAMP], [ISOLATED, Ids.HYDRO_GENERATOR]]:
        inventory.slots[0] = Stack.new(entry[1], 1)
        inventory.changed.emit()
        if not _check(await _place(entry[0]) and inventory.slots[0] == null, "colocação dedicada, gasto de um item: %d" % entry[1]):
            return false
        await create_timer(.24).timeout
    interaction.select(1)
    if not _check(await _set_role(BANK, Grid.BATTERY) and energy.role_at(SOURCE) == Grid.GENERATOR and energy.role_at(LIGHT) == Grid.LAMP and energy.role_at(ISOLATED) == Grid.HYDRO, "cinco dispositivos com papéis distintos"):
        return false
    _look_at(WIRE)
    if not await _wait(func() -> bool: return _target(WIRE), 1200):
        return false
    await _right_click()
    await _right_click()
    if not _check(energy.role_at(WIRE) == Grid.WIRE and energy.role_at(SOURCE) == Grid.GENERATOR and energy.blade_count(SOURCE) == 0, "condutor alterna apenas bateria; rotor vazio"):
        return false
    # Escavação do palco cria área livre no plano frontal do rotor, exceto piso.
    inventory.slots[0] = Stack.new(Ids.WINDMILL, 4)
    inventory.changed.emit()
    interaction.select(0)
    _look_at(SOURCE)
    if not await _wait(func() -> bool: return _target(SOURCE), 1200):
        return false
    for n in 3:
        await _right_click()
        if not _check(energy.blade_count(SOURCE) == n + 1 and inventory.count_of(Ids.WINDMILL) == 3 - n, "pá de moinho %d/3 instalada pelo clique" % (n + 1)):
            return false
    await _right_click()
    if not _check(energy.blade_count(SOURCE) == 3 and inventory.count_of(Ids.WINDMILL) == 1 and energy.paid_blades(SOURCE) == 3, "quarta pá rejeitada sem consumo"):
        return false
    interaction.select(1)
    Input.action_press("crouch")
    await physics_frame
    await _right_click()
    Input.action_release("crouch")
    if not _check(energy.blade_count(SOURCE) == 2 and inventory.count_of(Ids.WINDMILL) == 2 and energy.paid_blades(SOURCE) == 2, "Shift + mão vazia devolve uma pá paga"):
        return false
    interaction.select(0)
    _look_at(SOURCE)
    if not await _wait(func() -> bool: return _target(SOURCE), 1200):
        return false
    await _right_click()
    return _check(energy.blade_count(SOURCE) == 3 and energy.paid_blades(SOURCE) == 3, "reinstalação restaura três pás")


func _check_item_contract() -> void:
    for id: int in [Ids.WIND_GENERATOR,Ids.HYDRO_GENERATOR,Ids.ELECTRIC_LAMP,Ids.WINDMILL]:
        _check(Items.is_valid(id) and Items.creative_list().has(id), "item obtível, catálogo %d" % id)
        var tile := Items.icon_tile(id)
        var image: Image = Atlas.get_image()
        var origin := Vector2i(tile % 16, tile >> 4) * 32
        var opaque := 0
        for y in 32:
            for x in 32:
                opaque += int(image.get_pixelv(origin + Vector2i(x,y)).a > .5)
        _check(opaque > 40 and opaque < 1024 and Held.mesh_for(id) != null, "ícone e malha 3D %d" % id)
        var matched := false
        for recipe in Craft.RECIPES:
            if recipe.id != id:
                continue
            var cells: Array = []
            cells.resize(9)
            for y in recipe.pattern.size():
                for x in recipe.pattern[y].size():
                    var input: int = recipe.pattern[y][x]
                    if input > 0:
                        cells[y*3+x] = Stack.new(input,1)
            var result := Craft.match_grid(cells,3)
            matched = result.get("id") == id
            break
        _check(matched, "receita real sem colisão %d" % id)
    _check(not Items.is_valid(441), "nenhuma pá duplicada")

func _save_and_reopen() -> bool:
    world_scene.call("_leave_to_menu")
    if not _check(await _wait(_menu_open), "saída salva e retorna ao menu"):
        return false
    if not _check(manager.start_world(id), "reabre mesmo mundo") or not await _bind_scene():
        return false
    return _check(energy.blade_count(SOURCE) == 3 and energy.paid_blades(SOURCE) == 3
        and energy.device_item(SOURCE) == Ids.WIND_GENERATOR and energy.device_item(ISOLATED) == Ids.HYDRO_GENERATOR,
        "pás pagas, módulos dedicados persistem")


func _dropped_count(id_value: int) -> int:
    var total: int = inventory.count_of(id_value)
    for drop in world_scene.drops.get_children():
        if not drop.is_queued_for_deletion() and drop.item_id == id_value:
            total += drop.count
    return total


func _verify_refund() -> bool:
    # Mixed survival/creative blades: only the paid components return.
    interaction.set_active_hand(0)
    interaction.select(1)
    _look_at(SOURCE)
    if not await _wait(func() -> bool: return _target(SOURCE), 1200):
        return false
    Input.action_press("crouch")
    await physics_frame
    await _right_click()
    Input.action_release("crouch")
    if not _check(energy.blade_count(SOURCE) == 2 and energy.paid_blades(SOURCE) == 2, "retira uma pá já persistida"):
        return false
    inventory.slots[0] = Stack.new(Ids.WINDMILL, 3)
    inventory.changed.emit()
    interaction.select(0)
    world_scene.set_command_mode(true)
    var initial: int = inventory.count_of(Ids.WINDMILL)
    _look_at(SOURCE)
    if not await _wait(func() -> bool: return _target(SOURCE), 1200):
        return false
    await _right_click()
    if not _check(energy.blade_count(SOURCE) == 3 and energy.paid_blades(SOURCE) == 2 and inventory.count_of(Ids.WINDMILL) == initial, "pá criativa é instalada sem gasto nem crédito de sobrevivência"):
        return false
    world_scene.set_command_mode(false)
    inventory.slots[0] = Stack.new(Ids.PICK_IRON,1)
    inventory.changed.emit()
    var before_body := _dropped_count(Ids.WIND_GENERATOR)
    var before_sails := _dropped_count(Ids.WINDMILL)
    if not _check(await _break(SOURCE), "quebra por clique do gerador dedicado"):
        return false
    return _check(energy.role_at(SOURCE) == -1 and _dropped_count(Ids.WIND_GENERATOR) == before_body + 1 and _dropped_count(Ids.WINDMILL) == before_sails + 2,
        "quebra devolve corpo + apenas as duas pás pagas")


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
    _check_item_contract()
    var passed := _check(not id.is_empty() and manager.start_world(id), "mundo pacífico descartável iniciou")
    if passed:
        passed = await _bind_scene() and await _build_circuit() and await _save_and_reopen() and await _verify_refund()
    if passed:
        world_scene.call("_leave_to_menu")
        passed = _check(await _wait(_menu_open),
            "fecha preservando o estado final sem conversão de save")
    root.get_node("Sfx").stop_playback()
    await create_timer(0.30, true, false, true).timeout
    print("Energia em jogo: %d verificações, %d falhas" % [checks, failures])
    quit(int(not passed or failures>0))
