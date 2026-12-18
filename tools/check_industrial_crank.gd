extends SceneTree
## Manivela, motor e persistência do guincho 3×3 na arena descartável CBT1.
## Ações passam pelo controlador e pelos botões reais (sem Render/GPU).
## O terreno voxel, a rede elétrica e o corpo de colisão são reais.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const WorldEnergy = preload("res://scripts/systems/energy_world.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")

const CONTROLLER_PATH := "res://scripts/systems/industrial_world.gd"
const HOIST := Vector3i(0, 8, 0)
const SPARE_HOIST := Vector3i(8, 8, -4)
const SWITCH := Vector3i(0, 8, -3)
const BATTERY := Vector3i(0, 8, 1)
const PARKED := Vector3(0.5, 2.05, -2.5)
const PANELS := [Ids.PLANKS, Ids.GLASS, Ids.COLOR_WOOL + 2,
    Ids.COLOR_WOOL + 5, Ids.PLANKS, Ids.GLASS,
    Ids.GLASS, Ids.COLOR_WOOL + 7, Ids.PLANKS]

class FixturePlayer extends Node3D:
    var body := Body.new()

class FixtureGame extends Node:
    var player := FixturePlayer.new()
    var mobs: Node = null
    var drops: Node = null
    var creative := false
    var automation: Node

    func industrial_actor_blocked(cell: Vector3i) -> bool:
        return player.body.intersects_cell(cell.x, cell.y, cell.z)

    func place_actor(at: Vector3) -> void:
        player.position = at
        player.body.pos = at
        if automation != null:
            automation.actor_moved(at, true)


var world
var energy
var industry
var controller: Script
var game: FixtureGame
var saves: Node
var world_id := ""
var path := ""
var checks := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> bool:
    checks += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", message)
    return ok


func _block(cell: Vector3i) -> int:
    return world.get_block(cell.x, cell.y, cell.z)


func _put(cell: Vector3i, id: int) -> bool:
    return _block(cell) == id or world.set_block(cell.x, cell.y, cell.z, id)


func _machine(cell: Vector3i, kind: String, dir: int) -> bool:
    return _put(cell, industry.backing(kind)) and bool(industry.register(cell, kind, dir))


func _wait_until(test: Callable, seconds: float = 2.7) -> bool:
    var deadline := Time.get_ticks_msec() + roundi(seconds * 1000.0)
    while Time.get_ticks_msec() < deadline:
        if test.call():
            return true
        await process_frame
    return test.call()


func _wait_seconds(seconds: float) -> void:
    await create_timer(seconds, true, false, true).timeout


func _charge() -> int:
    return energy.charge_at(BATTERY)


func _reason() -> String:
    return String(industry.get_row(HOIST).get("message", ""))


func _matches(open: bool) -> bool:
    for y in range(3):
        for x in range(-1, 2):
            var pattern: int = PANELS[y * 3 + x + 1]
            if _block(Vector3i(x, 2 + y, 0)) != (Ids.AIR if open else pattern) \
                    or _block(Vector3i(x, 5 + y, 0)) != (pattern if open else Ids.AIR):
                return false
    return true


func _route_clear() -> bool:
    for x in range(-1, 2):
        for y in range(2, 5):
            for z in range(-2, 3):
                if _block(Vector3i(x, y, z)) != Ids.AIR:
                    return false
    return true


func _fixture() -> bool:
    for x in range(-2, 3):
        for z in range(-3, 4):
            if not _put(Vector3i(x, 1, z), Ids.STONE):
                return false
    for y in range(3):
        for x in range(-1, 2):
            if not _put(Vector3i(x, 2 + y, 0), PANELS[y * 3 + x + 1]):
                return false
    return _machine(HOIST, "hoist", 0) and _machine(SPARE_HOIST, "hoist", 3) \
        and _machine(SWITCH, "switch", 0) and _machine(Vector3i(0, 8, -1), "cable", 0) \
        and _machine(Vector3i(0, 8, -2), "cable", 0)


func _install_power() -> bool:
    if not _put(BATTERY, Ids.ENERGY_MODULE):
        return false
    for ignored in range(Grid.BATTERY):
        energy.cycle(BATTERY)
    return energy.role_at(BATTERY) == Grid.BATTERY \
        and energy.add_alchemical_charge(BATTERY, Grid.BATTERY_CAPACITY) == Grid.BATTERY_CAPACITY


func _boot(restoring: bool) -> bool:
    var meta: Dictionary = saves.load_meta(world_id)
    if meta.is_empty() or int(meta.get("chunk_format", 1)) != 1:
        return false
    world = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(world)
    world.setup(int(meta["seed"]), path, 2, false)
    world.set_process(false)
    for x in range(-1, 1):
        for z in range(-1, 1):
            var chunk := Chunk.new(x, z)
            chunk.allocate()
            if restoring:
                chunk.blocks = Storage.read_chunk(path, x, z)
                if chunk.blocks.size() != Chunk.VOLUME:
                    return false
                chunk.compute_heights()
                chunk.scan_torches()
                chunk.build_simulation_index(true)
            chunk.state = 1
            chunk.simulating = true
            world.chunks[Vector2i(x, z)] = chunk
    game = FixtureGame.new()
    root.add_child(game)
    game.add_child(game.player)
    game.place_actor(PARKED)
    var entities: Dictionary = saves.load_entities(world_id) if restoring else {}
    energy = WorldEnergy.new()
    root.add_child(energy)
    energy.setup(world, entities.get("energy_grid", {}))
    industry = controller.new()
    root.add_child(industry)
    industry.setup(game, world, energy, entities.get("industrial_workshop", {}))
    game.automation = industry
    return true


func _free_fixture() -> void:
    for participant in [industry, energy, world, game]:
        if is_instance_valid(participant):
            participant.queue_free()
    await process_frame
    await process_frame
    industry = null
    energy = null
    world = null
    game = null


func _turns() -> int:
    return int(industry.get_row(HOIST).get("crank_turns", -1))


func _persist(legacy: bool) -> bool:
    var saved_workshop: Dictionary = industry.save_state()
    var saved_energy: Dictionary = energy.save_state()
    var rows_ok: bool = saved_workshop.get("cells", []).all(func(row: Variant) -> bool:
        return row is Array and row.size() == 10)
    _check(saved_workshop.get("v") == 1 and rows_ok,
        "salva no esquema v1 com linhas de dez campos e compatibilidade retroativa")
    var saved_turns: Dictionary = saved_workshop.get("cranks", {})
    _check(int(saved_turns.get("0,8,0", 0)) == _turns(),
        "metadado opcional cranks guarda as voltas fora da linha do guincho")
    if legacy:
        saved_workshop.erase("cranks")
    if not _check(saves.save_entities(world_id, {"industrial_workshop": saved_workshop, "energy_grid": saved_energy}),
        "SaveManager gravou entities.json (legado v1=%s)" % legacy):
        return false
    world.save_modified_chunks()
    await _free_fixture()
    if not _check(_boot(true), "novos nós leram os quatro chunks e as entidades (legado v1=%s)" % legacy):
        return false
    await process_frame
    await process_frame
    return true


func _find_button(node: Node, pattern: String) -> Button:
    if node is Button and node.text.to_lower().contains(pattern):
        return node
    for child in node.get_children():
        var button := _find_button(child, pattern)
        if button != null:
            return button
    return null


func _test_hand_mechanism() -> bool:
    if not _check(industry.has_method("crank"), "API da manivela disponível"):
        return false
    _check(_matches(false) and _block(BATTERY) == Ids.AIR and _charge() == 0,
        "painel começa baixado, sem bateria instalada")
    _check(not industry.crank(SWITCH), "a alavanca não possui manivela")
    _check(industry.open_menu(HOIST), "menu real abre para o guincho")
    var crank_button := _find_button(industry, "manivela")
    var motor_button := _find_button(industry, "motor")
    _check(crank_button != null and motor_button != null and not crank_button.disabled and not motor_button.disabled,
        "menu oferece manivela e motor por ações separadas")
    if crank_button != null:
        crank_button.pressed.emit()
        _check(_turns() == 1 and _matches(false), "botão real dá a primeira volta, sem mover nada")
    else:
        _check(industry.crank(HOIST) and _turns() == 1 and _matches(false), "API dá a primeira volta sem mover nada")
    _check(industry.crank(HOIST) and _turns() == 2 and _matches(false),
        "segunda volta continua sem mover os nove blocos")
    var actor := Vector3(1.5, 5.05, 0.5)
    game.place_actor(actor)
    var before: int = world.terrain_revision
    _check(not industry.crank(HOIST) and _turns() == 2 and _matches(false) and world.terrain_revision == before
        and not game.player.body.overlaps(world, actor), "terceira volta bloqueada por jogador preserva dois giros e todo o painel")
    game.place_actor(PARKED)
    await _wait_seconds(0.45)
    _check(_turns() == 2 and _matches(false) and world.terrain_revision == before,
        "saída do jogador não gira a manivela sozinha")
    if not await _persist(false):
        return false
    _check(_turns() == 2 and _matches(false) and _block(BATTERY) == Ids.AIR,
        "reabertura mantém duas voltas pendentes, painel baixado e ausência de bateria")
    var action_ok: bool = industry.crank(HOIST)
    _check(action_ok and await _wait_until(func() -> bool: return _matches(true)),
        "a terceira volta após reabrir levanta o 3×3")
    _check(_turns() == 0 and _charge() == 0 and _route_clear(),
        "curso manual zera giros, libera vão e não requisita eletricidade")
    _check(industry.crank(HOIST) and industry.crank(HOIST) and _matches(true) and _turns() == 2,
        "duas voltas para descer conservam aberto")
    _check(industry.crank(HOIST) and _matches(false) and _turns() == 0 and _charge() == 0,
        "terceira volta manual desce os nove blocos sem bateria")
    _check(industry.crank(HOIST) and industry.crank(HOIST) and industry.crank(HOIST) and _matches(true),
        "pode levantar novamente e alternar com o motor")
    return true


func _test_motor() -> void:
    _check(_install_power() and _charge() == 12, "motor volta a ter 12 unidades de carga")
    _check(_machine(Vector3i(6, 8, -4), "cable", 0), "nova topologia lógica sem alterar posição da alavanca")
    await _wait_seconds(0.55)
    _check(_matches(true) and _charge() == 12 and industry.get_row(SWITCH).get("level") == false,
        "sinal baixo e remontagem de rede não desfazem movimento manual nem gastam carga")
    _check(industry.manual(SWITCH), "alavanca pede funcionamento elétrico")
    var high := await _wait_until(func() -> bool: return industry.get_row(Vector3i(0, 8, -1)).get("level") == true)
    _check(high and not industry.crank(HOIST) and _turns() == 0, "sinal alto recusa manivela sem acumular giros")
    _check(_matches(true) and _charge() == 12, "sinal alto não debita novamente um painel já levantado")
    _check(industry.manual(SWITCH) and await _wait_until(func() -> bool: return _matches(false)),
        "baixar alavanca usa motor elétrico para fechar")
    _check(_charge() == 6 and _turns() == 0, "o motor custa seis e não acumula giros")
    _check(industry.manual(SWITCH) and await _wait_until(func() -> bool: return _matches(true)),
        "subir alavanca usa motor elétrico para reabrir")
    _check(_charge() == 0 and _turns() == 0 and _route_clear(), "segundo curso elétrico consome as seis restantes")


func _test_legacy() -> bool:
    var low := func() -> bool: return industry.get_row(Vector3i(0, 8, -1)).get("level") == false
    _check(industry.manual(SWITCH) and await _wait_until(low),
        "desliga controle elétrico para simular gravação da versão velha")
    _check(industry.crank(HOIST) and industry.crank(HOIST) and _turns() == 2 and _matches(true),
        "gera progresso parcial antes de removê-lo da versão velha")
    if not await _persist(true):
        return false
    var loaded: Dictionary = industry.get_row(HOIST)
    _check(loaded.get("kind") == "hoist" and loaded.get("dir") == 0 and loaded.get("extended") == true
        and industry.get_row(SPARE_HOIST).get("dir") == 3, "v1 de dez campos mantém guincho levantado e orientação não padrão")
    _check(_matches(true) and _turns() == 0 and _charge() == 0 and industry.get_row(SWITCH).get("level") == false,
        "v1 sem campo de manivela inicia giros zerados e mantém alavanca/carga")
    return true


func _run() -> void:
    var profile := OS.get_environment("XDG_DATA_HOME").simplify_path()
    if not profile.begins_with("/tmp/") or not ProjectSettings.globalize_path("user://").simplify_path().begins_with(profile + "/"):
        printerr("Use XDG_DATA_HOME descartável dentro de /tmp.")
        quit(2)
        return
    root.get_node("Sfx").stop_playback()
    controller = load(CONTROLLER_PATH)
    if not _check(controller != null and controller.can_instantiate(), "controller industrial compilado"):
        quit(1)
        return
    saves = root.get_node("SaveManager")
    world_id = saves.create_world("QA manivela guincho", 1557406479, Ids.MODE_SURVIVAL, 0, 2)
    path = saves.world_path(world_id)
    if not _check(not world_id.is_empty() and _boot(false) and _fixture(), "montou guincho e circuito na arena descartável"):
        await _free_fixture()
        quit(1)
        return
    if await _test_hand_mechanism():
        await _test_motor()
        await _test_legacy()
    await _free_fixture()
    root.get_node("Sfx").stop_playback()
    await _wait_seconds(0.25)
    print("Manivela industrial 3x3: %d/%d verificações, %d falhas" % [checks - failures, checks, failures])
    quit(int(failures > 0))
