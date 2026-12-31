extends SceneTree
const Ids = preload("res://scripts/core/ids.gd")
const Items = preload("res://scripts/systems/item_database.gd")
const Craft = preload("res://scripts/systems/crafting_system.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Look = preload("res://scripts/systems/railway_visual.gd")
const A := Vector3i(0,104,-4)
const B := Vector3i(1,104,-4)
const C := Vector3i(2,104,-4)
const WIRE := A + Vector3i.FORWARD
const BATTERY := WIRE + Vector3i.LEFT
var game: Node3D
var count := 0
var failed := 0

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> bool:
    print("PASS " if ok else "FAIL ", label)
    count += 1
    failed += int(not ok)
    return ok

func _world_ready() -> bool:
    return is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn" and bool(current_scene.get("started"))

func _wait_world() -> bool:
    var until := Time.get_ticks_msec() + 25000
    while not _world_ready() and Time.get_ticks_msec() < until:
        await process_frame
    return _world_ready()

func _use(id: int, target: Dictionary) -> void:
    game.inventory.slots[0] = null if id == Ids.AIR else Stack.new(id, 1)
    game.inventory.changed.emit()
    game.interaction.select(0)
    game.interaction.target = target
    game.interaction._use_pending = true
    game.interaction._handle_use(0.0)

func _aim(at: Vector3, toward: Vector3) -> void:
    game.player.teleport(at)
    var offset: Vector3 = toward - game.player.eye_position()
    game.player.rotation.y = atan2(-offset.x, -offset.z)
    game.player.head.rotation.x = atan2(offset.y, Vector2(offset.x, offset.z).length())

func _finish() -> void:
    root.get_node("Sfx").stop_playback()
    await create_timer(.25).timeout
    print("TRILHO ENERGIZADO %d/%d" % [count - failed, count])
    quit(int(failed > 0))

func _run() -> void:
    var dir := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not (dir.begins_with("/tmp/") or "/qa/perf/data-test015-" in dir) or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(dir + "/"):
        quit(2)
        return
    var session := root.get_node("Game")
    var saves := root.get_node("SaveManager")
    _check(Ids.POWERED_TRACK == 431 and 431 in Items.creative_list(), "ID novo no catálogo")
    var gold := Ids.GOLD_INGOT
    var recipe: Array = [gold, Ids.ENERGY_MODULE, gold, gold, Ids.MINE_TRACK, gold, gold, Ids.STICK, gold]
    var grid: Array = []
    for id: int in recipe:
        grid.append(Stack.new(id, 1))
    var result = Craft.take_grid(grid, 3, null)
    _check(result != null and result.id == Ids.POWERED_TRACK and result.count == 6 and grid.count(null) == 9, "receita real de seis trilhos")
    var world_id: String = saves.create_world("QA trilho energizado", 1557406479, Ids.MODE_CREATIVE, 0, 3)
    if not session.start_world(world_id) or not await _wait_world():
        _check(false, "carregou cena solo")
        await _finish()
        return
    game = current_scene
    game.player.set_physics_process(false)
    game.world.set_process(false)
    for x in range(-2, 6):
        for z in range(-7, 1):
            game.world.set_block(x, 103, z, Ids.STONE)
            game.world.set_block(x, 104, z, Ids.AIR)
    _aim(Vector3(-1.5,104,-3.5), Vector3(A) + Vector3(.5, .02, .5))
    for at: Vector3i in [A, B, C]:
        _use(Ids.POWERED_TRACK if at == A else Ids.MINE_TRACK, {"pos": at + Vector3i.DOWN, "normal": Vector3i.UP, "dist": 4.8})
    var railway: Node3D = game.railway
    if not _check(railway._tracks.size() == 3 and railway._powered.has(A) and not railway._powered.has(B), "colocação real distingue trilho comum e energizado"):
        await _finish()
        return
    var powered_mesh: ArrayMesh = railway._views[A].mesh
    var ordinary_mesh := Look.track_mesh(10)
    var ordinary_colors: PackedColorArray = ordinary_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
    var powered_colors: PackedColorArray = powered_mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
    _check(ordinary_colors != powered_colors and powered_colors.size() == ordinary_colors.size(),
        "malha mantém traçado com liga dourada e cobre")
    _use(Ids.MINECART, {"pos": A + Vector3i.DOWN, "normal": Vector3i.UP, "dist": 4.8})
    if not _check(railway._carts.size() == 1, "coloca carrinho no trilho energizado sem carga"):
        await _finish()
        return
    var cart: Node3D = railway._carts[0]
    _aim(Vector3(-1.5,104,-3.5), cart.global_position + Vector3.UP * .32)
    _use(Ids.AIR, {"dist": 4.8})
    _check(game.player.mount == cart, "clique direito embarca")
    Input.action_press("move_forward")
    cart.ride_step(game.player, 1.0 / 60.0)
    Input.action_release("move_forward")
    _check(cart.speed > 0 and cart.speed < 1.0 and cart._boost_speed == 0, "W manual ainda funciona sem carga")
    for at: Vector3i in [WIRE, BATTERY]:
        game.world.set_block(at.x, at.y, at.z, Ids.ENERGY_MODULE)
    game.energy.cycle(BATTERY)
    game.energy.cycle(BATTERY)
    game.energy.add_alchemical_charge(BATTERY, 12)
    await process_frame
    await process_frame
    _check(game.energy.available_at(WIRE) == 12, "rede real traz carga da bateria ao condutor adjacente")
    # Rearranjo controlado para repetir a largada na mesma peça, sem remontar a cena.
    cart._going = false
    cart.speed = 0.0
    cart.ride_step(game.player, 1.0 / 60.0)
    Input.action_press("move_forward")
    cart.ride_step(game.player, 1.0 / 60.0)
    _check(cart.speed > cart.SPEED and game.energy.charge_at(BATTERY) == 10, "W aplica impulso e debita duas unidades")
    for i in 12:
        cart.ride_step(game.player, 1.0 / 60.0)
    Input.action_release("move_forward")
    _check(game.energy.charge_at(BATTERY) == 10, "manter W não debita por quadro")
    game.player.dismount()
    _check(game.save_game(), "salva mundo e energia")
    var state: Dictionary = saves.load_entities(world_id).railway_v1
    _check(state.v == 1 and state.rails.size() == 3 and state.rails[0].size() == 4
        and state.powered.size() == 1 and railway._decode_cell(state.powered[0]) == A, "save v1 aditivo registra o tipo sem mudar linhas legadas")
    session.return_to_menu()
    await scene_changed
    if not session.start_world(world_id) or not await _wait_world():
        _check(false, "reabre cena solo")
        await _finish()
        return
    game = current_scene
    _check(game.railway._tracks.size() == 3 and game.railway._powered.has(A)
        and game.railway._powered.size() == 1 and game.energy.charge_at(BATTERY) == 10,
        "reabre trilho comum, energizado e saldo sem duplicar")
    game.world.set_block(A.x, A.y-1, A.z, Ids.AIR)
    var has_drop := false
    for item in game.drops.get_children():
        if item.get("item_id") == Ids.POWERED_TRACK or item.get("id") == Ids.POWERED_TRACK:
            has_drop = true
    _check(has_drop and not game.railway._powered.has(A), "quebrar suporte derruba o item certo e limpa a faixa")
    await _finish()
