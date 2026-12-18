extends SceneTree
## Porta 2×2 construída com quatro pistões aderentes, uma alavanca, cabos
## de sinal e duas baterias. Mundo voxel e rede elétrica são reais; a
## arena consiste em quatro chunks vazios e um corpo do jogador de prova.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const WorldEnergy = preload("res://scripts/systems/energy_world.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")

const CONTROLLER_PATH := "res://scripts/systems/industrial_world.gd"
const DOOR_SWITCH := Vector3i(-4, 2, 0)
const BATTERIES := [Vector3i(-3, 2, -1), Vector3i(4, 2, -1)]
const PISTONS := [Vector3i(-2, 2, 0), Vector3i(-2, 3, 0), Vector3i(3, 2, 0), Vector3i(3, 3, 0)]
const OPEN := [Vector3i(-1, 2, 0), Vector3i(-1, 3, 0), Vector3i(2, 2, 0), Vector3i(2, 3, 0)]
const CLOSED := [Vector3i(0, 2, 0), Vector3i(0, 3, 0), Vector3i(1, 2, 0), Vector3i(1, 3, 0)]
const PANELS := [Ids.PLANKS, Ids.PLANKS, Ids.GLASS, Ids.GLASS]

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
var game := FixtureGame.new()
var count := 0
var failures := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, message: String) -> bool:
    count += 1
    failures += int(not ok)
    print("PASS " if ok else "FAIL ", message)
    return ok


func _block(cell: Vector3i) -> int:
    return world.get_block(cell.x, cell.y, cell.z)


func _put(cell: Vector3i, id: int) -> bool:
    return _block(cell) == id or world.set_block(cell.x, cell.y, cell.z, id)


func _machine(cell: Vector3i, kind: String, dir: int) -> bool:
    return _put(cell, industry.backing(kind)) and bool(industry.register(cell, kind, dir))


func _wait_until(test: Callable, seconds: float = 2.5) -> bool:
    var deadline := Time.get_ticks_msec() + roundi(seconds * 1000.0)
    while Time.get_ticks_msec() < deadline:
        if test.call():
            return true
        await process_frame
    return test.call()


func _wait_seconds(seconds: float) -> void:
    await create_timer(seconds, true, false, true).timeout


func _charge() -> int:
    var total := 0
    for p: Vector3i in BATTERIES:
        total += energy.charge_at(p)
    return total


func _charge_banks() -> void:
    for p: Vector3i in BATTERIES:
        energy.add_alchemical_charge(p, Grid.BATTERY_CAPACITY)


func _matches(is_closed: bool) -> bool:
    for j in PISTONS.size():
        if _block(OPEN[j]) != (Ids.AIR if is_closed else PANELS[j]) \
                or _block(CLOSED[j]) != (PANELS[j] if is_closed else Ids.AIR):
            return false
    return true


func _voxel_ray(x: float, y: float) -> Dictionary:
    return world.raycast(Vector3(x, y, -0.9), Vector3.BACK, 2.0)


func _power_connect() -> bool:
    # Fio universal (papel 0) liga os quatro atuadores à mesma reserva.
    # Os cabos industriais em z=+1 são uma rede de sinal distinta.
    for x in range(-3, 5):
        if not _put(Vector3i(x, 2, -1), Ids.ENERGY_MODULE):
            return false
    for x: int in [-2, 3]:
        if not _put(Vector3i(x, 3, -1), Ids.ENERGY_MODULE):
            return false
    for p: Vector3i in BATTERIES:
        for ignored in range(Grid.BATTERY):
            energy.cycle(p)
        if energy.role_at(p) != Grid.BATTERY:
            return false
    return true


func _fixture() -> bool:
    for x in range(-4, 6):
        if not _put(Vector3i(x, 1, 0), Ids.STONE):
            return false
    for i in PISTONS.size():
        if not _machine(PISTONS[i], "sticky", 1 if PISTONS[i].x < 0 else 3) \
                or not _put(OPEN[i], PANELS[i]):
            return false
    # O cabo toca a porta apenas por trás, no eixo do pistão. A parte
    # transversal passa acima e deslocada um Z: não tapa o vão nem fica
    # diretamente sobre os painéis que os pistões devem poder mover.
    for x in range(-3, 5):
        if not _machine(Vector3i(x, 4, 1), "cable", 1):
            return false
    for x: int in [-3, 4]:
        for y in range(2, 5):
            if not _machine(Vector3i(x, y, 0), "cable", 1):
                return false
    return _machine(DOOR_SWITCH, "switch", 1) and _power_connect()


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    if not ResourceLoader.exists(CONTROLLER_PATH):
        _check(false, "controlador industrial ainda não está no snapshot")
        quit(1)
        return
    var controller: Script = load(CONTROLLER_PATH)
    if controller == null or not controller.can_instantiate():
        _check(false, "controlador industrial compilou")
        quit(1)
        return
    world = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(world)
    world.setup(1557406479, "", 2, false)
    world.set_process(false)
    for x in range(-1, 1):
        for z in range(-1, 1):
            var chunk := Chunk.new(x, z)
            chunk.allocate()
            chunk.state = 1
            chunk.simulating = true
            world.chunks[Vector2i(x, z)] = chunk
    root.add_child(game)
    game.add_child(game.player)
    game.place_actor(Vector3(0.5, 2.05, -2.5))
    energy = WorldEnergy.new()
    root.add_child(energy)
    energy.setup(world, {})
    industry = controller.new()
    root.add_child(industry)
    industry.setup(game, world, energy)
    game.automation = industry
    if not _check(_fixture(), "cadastrou 4 pistões, 1 alavanca, cabos e dois bancos reais em duas bordas"):
        quit(1)
        return
    await process_frame
    for i in PISTONS.size():
        var row: Dictionary = industry.get_row(PISTONS[i])
        _check(row.get("kind") == "sticky" and row.get("dir") == (1 if i < 2 else 3),
            "pistão %d mantém sentido do curso para dentro" % i)
    _check(_matches(false), "porta inicialmente aberta, 4 painéis recolhidos nos bolsos")

    _check(industry.manual(DOOR_SWITCH), "alavanca aceita acionamento sem energia")
    await _wait_seconds(0.25)
    _check(_matches(false) and _charge() == 0, "sem energia, sinal não move painel")
    _charge_banks()
    _check(await _wait_until(func() -> bool: return _matches(true)), "energia chegando retenta fechamento mantido pela alavanca")
    var after_close := _charge()
    _check(after_close == 2 * Grid.BATTERY_CAPACITY - 8, "quatro extensões pagam das baterias exatamente 8 de carga")
    for x: float in [0.5, 1.5]:
        for y: float in [2.5, 3.5]:
            _check(Vector3i(_voxel_ray(x, y).get("pos", Vector3i(-99, -99, -99))) == Vector3i(floori(x), floori(y), 0),
                "vão fechado é sólido para raycast (%s,%s)" % [x, y])

    _check(industry.manual(DOOR_SWITCH), "mesma alavanca pede abertura")
    _check(await _wait_until(func() -> bool: return _matches(false)), "quatro aderentes trazem os painéis de volta")
    _check(_charge() == after_close - 8, "quatro retrações pagam exatamente 8 de carga")
    for x: float in [0.5, 1.5]:
        for y: float in [2.5, 3.5]:
            var hit := _voxel_ray(x, y)
            _check(hit.is_empty() or Vector3i(hit["pos"]).z > 0, "os quatro vãos ficam livres com o painel aberto")
    for x: float in [0.5, 1.5]:
        game.player.body.pos = Vector3(x, 2.05, -0.9)
        game.player.body.move(world, Vector3.BACK * 2.3)
        _check(game.player.body.pos.z > 1.2, "corpo real percorre o vão aberto na coluna %.1f" % x)
    _charge_banks()
    game.place_actor(Vector3(0.5, 2.05, 0.5))
    _check(industry.manual(DOOR_SWITCH), "pedido de fechamento com jogador no vão")
    await _wait_seconds(0.25)
    _check(_block(CLOSED[0]) == Ids.AIR and _block(CLOSED[1]) == Ids.AIR
        and not game.player.body.overlaps(world, game.player.body.pos), "os painéis não esmagam corpo nas duas alturas")
    game.place_actor(Vector3(0.5, 2.05, -2.5))
    _check(await _wait_until(func() -> bool: return _matches(true)), "tirar o jogador do caminho permite retry local")

    _charge_banks()
    _check(industry.manual(DOOR_SWITCH) and await _wait_until(func() -> bool: return _matches(false)), "reabre antes de testar bloqueio do terreno")
    var obstacle: Vector3i = CLOSED[0]
    _check(_put(obstacle, Ids.BEDROCK), "introduz obstáculo imóvel em um dos slots")
    _check(industry.manual(DOOR_SWITCH), "nova tentativa de fechar por um obstáculo do mundo")
    await _wait_seconds(0.25)
    _check(_block(obstacle) == Ids.BEDROCK and _block(OPEN[0]) == PANELS[0],
        "obstáculo e painel correspondente ficam intactos")
    _check(_put(obstacle, Ids.AIR), "remoção do obstáculo por edição local")
    _check(await _wait_until(func() -> bool: return _matches(true)), "remover obstáculo permite fechar sem repor blocos")
    _charge_banks()
    _check(industry.manual(DOOR_SWITCH) and await _wait_until(func() -> bool: return _matches(false)), "volta à abertura completa")
    var spare := _charge()
    var revision: int = world.terrain_revision
    await _wait_seconds(1.1)
    _check(_matches(false) and _charge() == spare and world.terrain_revision == revision,
        "alavanca desligada: nem consumo em repouso, nem edição ou duplicação periódica")
    print("Porta industrial 2x2: %d/%d verificações, %d falhas" % [count - failures, count, failures])
    root.get_node("Sfx").stop_playback()
    industry.queue_free()
    energy.queue_free()
    world.queue_free()
    game.queue_free()
    await create_timer(0.30, true, false, true).timeout
    quit(int(failures > 0))
