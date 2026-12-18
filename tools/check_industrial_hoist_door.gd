extends SceneTree
## Integração do guincho 3×3 em terreno voxel, rede elétrica e colisão reais.
## Os chunks vazios são uma arena controlada; SaveManager e CBT1 gravam e
## reabrem a arena em um perfil descartável. Não usa a cena de jogo inteira.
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
    if not _machine(HOIST, "hoist", 0) or not _machine(SPARE_HOIST, "hoist", 3) \
            or not _machine(SWITCH, "switch", 0) or not _machine(Vector3i(0, 8, -1), "cable", 0) \
            or not _machine(Vector3i(0, 8, -2), "cable", 0) or not _put(BATTERY, Ids.ENERGY_MODULE):
        return false
    for ignored in range(Grid.BATTERY):
        energy.cycle(BATTERY)
    return energy.role_at(BATTERY) == Grid.BATTERY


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


func _persist_open() -> bool:
    var saved_workshop: Dictionary = industry.save_state()
    var saved_energy: Dictionary = energy.save_state()
    if not _check(saves.save_entities(world_id, {"industrial_workshop": saved_workshop, "energy_grid": saved_energy})
        and world.save_modified_chunks() == 4, "SaveManager gravou entidades e quatro chunks CBT1 da arena"):
        return false
    await _free_fixture()
    if not _check(_boot(true), "novo terreno e controladores leem os arquivos do perfil"):
        return false
    await _wait_seconds(0.30)
    var hoist: Dictionary = industry.get_row(HOIST)
    _check(hoist.get("kind") == "hoist" and hoist.get("dir") == 0 and hoist.get("extended") == true
        and industry.get_row(SPARE_HOIST).get("dir") == 3, "guarda estado levantado e orientações +Z e −X")
    _check(industry.get_row(SWITCH).get("level") == true and _charge() == 6 and _matches(true) and _route_clear(),
        "reabrir preserva alavanca, 6 de carga, nove IDs levantados e passagem; não repete transição")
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
    world_id = saves.create_world("QA alçapão guincho", 1557406479, Ids.MODE_SURVIVAL, 0, 2)
    path = saves.world_path(world_id)
    if not _check(not world_id.is_empty() and _boot(false) and _fixture(), "montou guincho, alavanca, dois cabos, bateria, nove painéis em prova CBT1"):
        await _free_fixture()
        quit(1)
        return
    _check(_matches(false) and _charge() == 0, "começa fechado e sem carga")
    for x in range(-1, 2):
        for y in range(2, 5):
            var trace: Dictionary = world.raycast(Vector3(x + 0.5, y + 0.5, -2.25), Vector3.BACK, 4.5)
            _check(trace.get("pos") == Vector3i(x, y, 0), "raio no vão fechado bate em painel %s" % Vector2i(x, y))

    _check(industry.manual(SWITCH), "alavanca envia sinal de abrir")
    _check(energy.add_alchemical_charge(BATTERY, 5) == 5, "rede registra cinco unidades inicialmente")
    var tried_charge := await _wait_until(func() -> bool: return _reason().contains("carga"))
    _check(tried_charge and _matches(false) and _charge() == 5,
        "precisa de seis: débito incompleto não paga nem altera painel; motivo: %s" % _reason())
    var obstacle := Vector3i(1, 6, 0)
    _check(_put(obstacle, Ids.BEDROCK), "obstrução no bolsão superior durante pedido de abrir")
    _check(energy.add_alchemical_charge(BATTERY, 7) == 7, "bateria cheia realmente alimenta o mesmo componente")
    var tried_jam := await _wait_until(func() -> bool: return _reason().contains("obstru"))
    var pattern_intact := true
    for y in range(2, 5):
        for x in range(-1, 2):
            pattern_intact = pattern_intact and _block(Vector3i(x, y, 0)) == PANELS[(y - 2) * 3 + x + 1]
    _check(tried_jam and pattern_intact and _block(obstacle) == Ids.BEDROCK and _charge() == 12,
        "um obstáculo veta todos os nove movimentos e nenhum custo é cobrado")
    _check(_put(obstacle, Ids.AIR), "retira o obstáculo sem tocar na alavanca")
    if not _check(await _wait_until(func() -> bool: return _matches(true)),
        "sinal mantido e caminho livre levantam o painel"):
        printerr("Estado do guincho ", industry.get_row(HOIST))
        await _free_fixture()
        quit(1)
        return
    _check(_route_clear() and _charge() == 6, "passagem 3×3 fica toda vazia de z=-2 a +2; subir custou exatamente seis")
    for x in range(-1, 2):
        var start := Vector3(x + 0.5, 2.05, -2.25)
        var end := Vector3(x + 0.5, 2.05, 2.25)
        game.player.body.pos = start
        game.player.body.move(world, end - start)
        var forwards: bool = game.player.body.pos.is_equal_approx(end)
        game.player.body.move(world, start - end)
        _check(forwards and game.player.body.pos.is_equal_approx(start), "corpo cruza a coluna %d nos dois sentidos" % x)

    if not await _persist_open():
        await _free_fixture()
        quit(1)
        return
    var source_chunk := Vector2i(0, -1)
    world.chunks[source_chunk].simulating = false
    world.simulation_deactivated.emit(source_chunk)
    await _wait_seconds(.45)
    _check(_matches(true) and _charge() == 6 and industry.get_row(SWITCH).level,
        "descarregar alavanca não fecha o painel nem gasta carga")
    world.chunks[source_chunk].simulating = true
    world.simulation_activated.emit(source_chunk)
    await _wait_seconds(.45)
    _check(_matches(true) and _charge() == 6 and industry.get_row(HOIST).last_input,
        "retorno da alavanca restaura leitura sem movimentar a porta")
    game.place_actor(Vector3(-0.5, 2.05, 0.5))
    _check(industry.manual(SWITCH), "alavanca restaurada pede descer sobre o vão ocupado")
    var tried_actor := await _wait_until(func() -> bool: return _reason().contains("obstru"))
    _check(tried_actor and _matches(true) and _route_clear() and _charge() == 6 and not game.player.body.overlaps(world, game.player.body.pos),
        "um ator veta todo o painel; sem esmagamento, edição parcial ou débito")
    var saved_pending: Dictionary = industry.save_state()
    _check(saved_pending.get("pending_hoists", {}).get("0,8,0") == false
        and saves.save_entities(world_id, {"industrial_workshop": saved_pending, "energy_grid": energy.save_state()})
        and world.save_modified_chunks() == 0, "salva pedido legítimo enquanto o jogador bloqueia a porta")
    await _free_fixture()
    if not _check(_boot(true), "reabre a arena com pedido de fechar salvo"):
        await _free_fixture()
        quit(1)
        return
    game.place_actor(Vector3(-0.5, 2.05, 0.5))
    await _wait_seconds(.45)
    _check(_matches(true) and _charge() == 6 and not industry.get_row(HOIST).demand,
        "pedido de fechar sobrevive ao save, ainda sem passar pelo jogador")
    game.place_actor(PARKED)
    _check(await _wait_until(func() -> bool: return _matches(false)),
        "sair da lateral do vão faz retry local sem religar a alavanca")
    _check(_charge() == 0 and industry.get_row(HOIST).get("extended") == false,
        "baixar custou exatamente seis; os nove IDs originais voltaram aos mesmos lugares")
    var revision: int = world.terrain_revision
    await _wait_seconds(1.1)
    _check(_matches(false) and world.terrain_revision == revision,
        "fechada e com sinal baixo, fica parada sem editar o terreno")
    await _free_fixture()
    root.get_node("Sfx").stop_playback()
    await _wait_seconds(0.3)
    print("Guincho industrial 3x3: %d/%d verificações, %d falhas" % [checks - failures, checks, failures])
    quit(int(failures > 0))
