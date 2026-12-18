extends SceneTree
## Aceitação da oficina com mundo/chunks/rede/controlador do jogo, e só
## baús/entrega de drops/ator encapsulados em uma fixture de GameWorld.
## Use XDG_DATA_HOME descartável. A reabertura desta fixture é via JSON em RAM.

const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Stock = preload("res://scripts/systems/industrial_stock.gd")
const Grid = preload("res://scripts/systems/energy_grid.gd")
const Energy = preload("res://scripts/systems/energy_world.gd")
const SOURCE := Vector3i(3, 5, 4)
const FEED := Vector3i(3, 4, 4)
const BENCH := Vector3i(4, 4, 4)
const TAKE := Vector3i(4, 3, 4)
const CHEST := Vector3i(5, 3, 4)
const BENCH_BAT := Vector3i(4, 4, 3)
const CRUSHER := Vector3i(8, 4, 4)
const CRUSHER_BAT := Vector3i(8, 4, 3)
const BUTTON := Vector3i(9, 4, 10)
const REPEATER := Vector3i(10, 4, 10)
const DISPENSER := Vector3i(11, 4, 10)
const FRONT := Vector3i(12, 4, 10)
const DISP_BAT := Vector3i(11, 4, 9)

class DropWitness extends Node3D:
    var events: Array[Dictionary] = []
    func spawn(at: Vector3, id: int, count: int, _durability: int = -1, speed: Vector3 = Vector3.ZERO) -> void:
        events.append({"at": at, "id": id, "count": count, "speed": speed})

class GameFixture extends Node:
    var chests: Dictionary[Vector3i, Array] = {}
    var drops := DropWitness.new()
    func get_chest_slots(cell: Vector3i) -> Array:
        return chests.get(cell, [])
    func industrial_actor_blocked(_cell: Vector3i) -> bool:
        return false

var _checks := 0
var _failed := 0
var _world
var _energy
var _industry
var _game := GameFixture.new()
var _controller: Script

func _initialize() -> void:
    _run.call_deferred()

func _check(ok: bool, label: String) -> bool:
    _checks += 1
    _failed += int(not ok)
    print("PASS " if ok else "FAIL ", label)
    return ok

func _put(cell: Vector3i, id: int) -> bool:
    return _world.get_block(cell.x, cell.y, cell.z) == id or _world.set_block(cell.x, cell.y, cell.z, id)

func _build(kind: String, cell: Vector3i) -> bool:
    return _put(cell, _industry.backing(kind)) and _industry.register(cell, kind, 1)

func _bank(cell: Vector3i) -> bool:
    if not _put(cell, Ids.ENERGY_MODULE):
        return false
    _energy.cycle(cell)
    _energy.cycle(cell)
    return _energy.role_at(cell) == Grid.BATTERY

func _row(cell: Vector3i) -> Dictionary:
    return _industry.get_row(cell)

func _count(cell: Vector3i, side: String, id: int) -> int:
    return int(_row(cell).get(side, {}).get(id, 0))

func _chest_count(cell: Vector3i, id: int) -> int:
    var n := 0
    for stack: Variant in _game.get_chest_slots(cell):
        if stack != null and stack.id == id:
            n += stack.count
    return n

func _until(predicate: Callable, seconds: float = 2.4) -> bool:
    var deadline := Time.get_ticks_msec()+roundi(seconds*1000.0)
    while not predicate.call() and Time.get_ticks_msec() < deadline:
        await process_frame
    return predicate.call()

func _wire(energy_state: Dictionary = {}, industry_state: Dictionary = {}) -> void:
    _energy = Energy.new()
    root.add_child(_energy)
    _energy.setup(_world, energy_state)
    _industry = _controller.new()
    root.add_child(_industry)
    _industry.setup(_game, _world, _energy, industry_state)

func _run() -> void:
    root.get_node("Sfx").stop_playback()
    _controller = load("res://scripts/systems/industrial_world.gd")
    if not _check(_controller != null and _controller.can_instantiate(), "controlador real disponível"):
        quit(1)
        return
    _world = load("res://scripts/voxel/voxel_world.gd").new()
    root.add_child(_world)
    _world.setup(1557406479, "", 2, false)
    _world.set_process(false)
    var chunk := Chunk.new(0, 0)
    chunk.allocate()
    chunk.state = 1
    chunk.simulating = true
    _world.chunks[Vector2i.ZERO] = chunk
    root.add_child(_game)
    _game.add_child(_game.drops)
    _wire()
    if not _check(_put(SOURCE, Ids.CHEST) and _put(CHEST, Ids.CHEST)
        and _build("hopper", FEED) and _build("bench", BENCH) and _build("hopper", TAKE)
        and _build("crusher", CRUSHER) and _build("button", BUTTON)
        and _build("repeater", REPEATER) and _build("dispenser", DISPENSER)
        and _bank(BENCH_BAT) and _bank(CRUSHER_BAT) and _bank(DISP_BAT), "cadastrou linha, triturador, circuito de pulso e três bancos"):
        quit(1)
        return
    _game.chests[SOURCE] = [Stack.new(Ids.LOG_OAK, 1)]
    _game.chests[CHEST] = [Stack.new(Ids.DIRT, 64)]
    _industry.wake_near(SOURCE)
    _check(await _until(func() -> bool: return "Sem carga" in _row(BENCH).message, 3.8), "sem carga, funil entrega o insumo mas a bancada espera")
    _check(_chest_count(SOURCE, Ids.LOG_OAK) == 0 and _count(FEED, "input", Ids.LOG_OAK) == 0
        and _count(BENCH, "input", Ids.LOG_OAK) == 1 and _count(BENCH, "output", Ids.PLANKS) == 0,
        "o único tronco muda de lugar; sem duplicação ou tábua gratuita")
    _energy.add_alchemical_charge(BENCH_BAT, 6)
    _check(await _until(func() -> bool: return _count(TAKE, "input", Ids.PLANKS) > 0), "funil de baixo retira a saída da bancada com energia")
    _check(_count(BENCH, "output", Ids.PLANKS) + _count(TAKE, "input", Ids.PLANKS) == 4
        and _chest_count(CHEST, Ids.DIRT) == 64 and _count(BENCH, "input", Ids.LOG_OAK) == 0
        and _energy.charge_at(BENCH_BAT) == 5 and _game.drops.events.is_empty(),
        "baú bloqueado mantém as quatro tábuas em buffers; lote custa uma unidade")
    _game.chests[CHEST][0] = null
    _industry.wake_near(CHEST)
    var emptied := func() -> bool: return _chest_count(CHEST, Ids.PLANKS) == 4

    Stock.put(_row(CRUSHER).input, Ids.COBBLE, 1)
    Stock.put(_row(CRUSHER).output, Ids.GRAVEL, Stock.MAX_PER_TYPE)
    _energy.add_alchemical_charge(CRUSHER_BAT, 5)
    _industry.wake_near(CRUSHER)
    _check(await _until(func() -> bool: return "espaço" in _row(CRUSHER).message), "triturador detecta saída cheia antes de debitar")
    _check(_count(CRUSHER, "input", Ids.COBBLE) == 1 and _count(CRUSHER, "output", Ids.GRAVEL) == 16
        and _energy.charge_at(CRUSHER_BAT) == 5, "triturador bloqueado preserva material e bateria")
    Stock.take(_row(CRUSHER).output, Ids.GRAVEL, 1)
    _industry.wake_near(CRUSHER)
    _check(await _until(func() -> bool: return _count(CRUSHER, "input", Ids.COBBLE) == 0), "triturador retoma ao liberar um espaço")
    _check(_count(CRUSHER, "output", Ids.GRAVEL) == 16 and _energy.charge_at(CRUSHER_BAT) == 3, "pedregulho vira um cascalho, custo dois")

    Stock.put(_row(DISPENSER).input, Ids.PLANKS, 3)
    _energy.add_alchemical_charge(DISP_BAT, 4)
    _check(_industry.manual(BUTTON), "aceita clique no botão ligado ao repetidor")
    _check(await _until(func() -> bool: return not _row(BUTTON).level and not _row(REPEATER).level, 1.0),
        "botão solta antes de 1 s e o pulso curto ainda aguarda no repetidor")
    _check(_game.drops.events.is_empty(), "não há emissão prematura")
    _check(await _until(func() -> bool: return _game.drops.events.size() == 1), "pulso curto chega ao dispensador depois de 1 s")
    _check(await _until(func() -> bool: return not _row(REPEATER).level), "a borda de descida curta também atravessa o repetidor")
    var drop: Dictionary = _game.drops.events.front() if not _game.drops.events.is_empty() else {}
    _check(_game.drops.events.size() == 1 and drop.get("id") == Ids.PLANKS and drop.get("count") == 1
        and drop.get("at") == Vector3(FRONT)+Vector3(0.5, 0.38, 0.5) and drop.get("speed") == Vector3.RIGHT*2.0
        and _count(DISPENSER,"input",Ids.PLANKS) == 2 and _energy.charge_at(DISP_BAT) == 3,
        "um item existente e uma unidade de carga por borda de subida, na frente certa")
    _put(FRONT, Ids.STONE)
    _industry.manual(BUTTON)
    _check(await _until(func() -> bool: return "obstruída" in _row(DISPENSER).message), "face sólida bloqueia o próximo pulso")
    _check(await _until(func() -> bool: return not _row(REPEATER).level)
        and _game.drops.events.size() == 1 and _count(DISPENSER, "input", Ids.PLANKS) == 2
        and _energy.charge_at(DISP_BAT) == 3, "pulso bloqueado não derruba nem paga")
    _put(FRONT, Ids.AIR)
    _check(await _until(emptied, 8.0), "saída liberada recebe as quatro tábuas no baú")
    _check(_count(BENCH,"output",Ids.PLANKS) == 0 and _count(TAKE,"input",Ids.PLANKS) == 0
        and _game.drops.events.size() == 1 and _energy.charge_at(BENCH_BAT) == 5, "transporte termina sem cópia, queda ou consumo extra")

    var full: Array = []
    for slot in range(26):
        full.append(Stack.new(Ids.STONE, 64))
    full.append(Stack.new(Ids.PLANKS, 63))
    _game.chests[CHEST] = full
    Stock.put(_row(TAKE).input, Ids.DIRT, 1)
    Stock.put(_row(TAKE).input, Ids.PLANKS, 2)
    _industry.wake_near(CHEST)
    _check(await _until(func() -> bool: return _chest_count(CHEST, Ids.PLANKS) == 64),
        "funil enche a pilha compatível mesmo quando o primeiro tipo não cabe")
    _check(_count(TAKE, "input", Ids.DIRT) == 1 and _count(TAKE, "input", Ids.PLANKS) == 1,
        "itens sem espaço continuam no funil, sem perda nem duplicação")
    full[0] = null
    _industry.wake_near(CHEST)
    _check(await _until(func() -> bool: return _chest_count(CHEST, Ids.DIRT) == 1),
        "evento de espaço livre faz o funil retomar o tipo em espera")
    full[1] = null
    _industry.wake_near(CHEST)
    _check(await _until(func() -> bool: return _count(TAKE, "input", Ids.PLANKS) == 0),
        "espaço adicional esvazia o funil sem repetir a produção")
    _game.chests[CHEST] = [Stack.new(Ids.PLANKS, 4)]

    var saved: Dictionary = JSON.parse_string(JSON.stringify({"industry": _industry.save_state(), "energy": _energy.save_state()}))
    _industry.free()
    _energy.free()
    _wire(saved.energy, saved.industry)
    await create_timer(0.24).timeout
    _check(_count(CRUSHER, "output", Ids.GRAVEL) == 16 and _count(DISPENSER, "input", Ids.PLANKS) == 2
        and _energy.charge_at(CRUSHER_BAT) == 3 and _energy.charge_at(DISP_BAT) == 3,
        "JSON reaberto preserva estoques tipados e carga paga")
    _check(_chest_count(CHEST, Ids.PLANKS) == 4 and _game.drops.events.size() == 1
        and not _row(BUTTON).level and not _row(REPEATER).level and _row(REPEATER).signal_events.is_empty()
        and not _row(DISPENSER).pulse, "reabrir não repete produção nem pulso já gasto")
    print("INDUSTRIAL_FLOW_WITNESS %d/%d" % [_checks-_failed,_checks])
    quit(int(_failed > 0))
