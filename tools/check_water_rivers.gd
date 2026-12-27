extends SceneTree
## Canal de pedra em memória atravessando a divisa x = 0.
## Exercita o simulador real sem abrir perfil, salvar mundo ou carregar cena.
const Ids = preload("res://scripts/core/ids.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Volume = preload("res://scripts/living/volume.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const START := -4
const ROW := 8
var failures := 0
var checks := 0


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        failures += 1
        print("FAIL ", label)


func _channel(y: int, living := true):
    var world = load("res://scripts/voxel/voxel_world.gd").new()
    # A fila de edições só roda quando o mundo representa uma sessão solo.
    world.world_dir = "user://water_fixture_%d" % Time.get_ticks_usec()
    world._solid_tbl = Blocks.SOLID
    world.living = living
    for cx in [-1, 0]:
        var ch := Chunk.new(cx, 0)
        ch.allocate()
        if living:
            ch.living = Volume.new()
            ch.living.blocks.resize((Volume.HIGH - Volume.LOW + 1) * 256)
            ch.living.blocks.fill(Ids.STONE)
            ch.living.top.resize(256)
            ch.living.top.fill(Volume.HIGH)
            ch.living.highest = Volume.HIGH
        ch.blocks.fill(Ids.STONE)
        for x in range(START, START + 10):
            if x >> 4 != cx:
                continue
            for h in range(y, y + 4):
                var index := (x & 15) + (ROW << 4) + (h << 8)
                if living:
                    ch.living.blocks[Volume.OFFSET + index] = Ids.AIR
                if h >= 0 and h < 128:
                    ch.blocks[index] = Ids.AIR
        ch.compute_heights()
        ch.state = 1
        ch.simulating = true
        world.chunks[Vector2i(cx, 0)] = ch
    return world


func _settle(world, label: String) -> void:
    for tick in 100:
        world._resume_simulation()
        if world._resume_jobs.is_empty() and world._water_pending.is_empty():
            return
        world._update_water(world.WATER_TICK)
    _check(false, label + " não estabilizou em 100 passos")


func _drain(world, y: int, source_y: int) -> void:
    _check(world.set_block(START, source_y, ROW, Ids.AIR), "retirar fonte y=%d" % source_y)
    _settle(world, "drenagem")
    for x in range(START, START + 8):
        for h in range(y, source_y + 1):
            _check(world.get_block(x, h, ROW) == Ids.AIR, "resíduo em x=%d y=%d" % [x, h])
    for ch in world.chunks.values():
        _check(ch.flowing.is_empty(), "fluxo residual no índice do chunk %d" % ch.cx)


func _levels(y: int, living: bool) -> void:
    var w = _channel(y, living)
    _check(w.set_block(START, y, ROW, Ids.WATER), "criar fonte y=%d" % y)
    _settle(w, "canal")
    _check(w.get_block(START, y, ROW) == Ids.WATER, "preservar a fonte")
    for distance in range(1, 8):
        var x := START + distance
        var id: int = w.get_block(x, y, ROW)
        var altitude := y + (8 - distance) / 8.0
        _check(id == Ids.FLOW_FIRST + distance - 1, "nível %d em y=%d" % [distance, y])
        _check(w.water_contains(Vector3(x + .5, altitude - .01, ROW + .5)), "dentro da corrente %d" % distance)
        _check(not w.water_contains(Vector3(x + .5, altitude + .01, ROW + .5)), "acima da corrente %d" % distance)
    _check(w.get_block(START + 8, y, ROW) == Ids.AIR, "parar depois de sete blocos")
    _check(w.water_current(Vector3(-.5, y + .1, ROW + .5)).x > 0, "fluxo cruza x=0")
    _check(w.set_block(0, y, ROW, Ids.STONE), "fechar canal")
    _settle(w, "represamento")
    _check(w.get_block(-1, y, ROW) == Ids.FLOW_FIRST + 2 and w.get_block(1, y, ROW) == Ids.AIR,
        "barreira preserva montante e drena jusante")
    _check(w.set_block(0, y, ROW, Ids.AIR), "abrir canal")
    _settle(w, "reabertura")
    _check(w.get_block(3, y, ROW) == Ids.FLOW_LAST, "fluxo retorna após retirar barreira")
    _drain(w, y, y)
    w.free()


func _plants(y: int) -> void:
    var w = _channel(y)
    var row := [Ids.FLOWER_RED, Ids.FLOWER_YELLOW, Ids.TALL_GRASS, Ids.LONG_GRASS,
        Ids.BLUE_FLOWER, Ids.WHITE_FLOWER, Ids.SNOW_LAYER_FIRST, Ids.FLOWER_RED]
    for i in row.size():
        var x := START + i + 1
        var placed: bool = w.place_long_grass(Vector3i(x, y, ROW)) if row[i] == Ids.LONG_GRASS else w.set_block(x, y, ROW, row[i])
        _check(placed, "instalar obstáculo %d em y=%d" % [row[i], y])
    w.set_block(START, y, ROW, Ids.WATER)
    _settle(w, "plantas")
    for step in range(1, 8):
        _check(w.get_block(START + step, y, ROW) == Ids.FLOW_FIRST + step - 1,
            "corrente substitui obstáculo %d em y=%d" % [row[step - 1], y])
    _check(w.get_block(0, y + 1, ROW) == Ids.AIR, "sem topo de capim solto em y=%d" % y)
    _check(w.get_block(4, y, ROW) == Ids.FLOWER_RED, "flor além do alcance permanece")
    _drain(w, y, y)
    w.free()


func _waterfall() -> void:
    var w = _channel(64)
    w.set_block(START, 64, ROW, Ids.FLOWER_RED)
    w.set_block(START, 67, ROW, Ids.WATER)
    _settle(w, "cascata")
    for y in range(64, 67):
        _check(w.get_block(START, y, ROW) == Ids.FLOW_FALLING, "queda vertical y=%d" % y)
    _check(w.water_current(Vector3(-3.5, 66.3, ROW + .5)).y < 0, "corrente para baixo")
    _check(w.get_block(-3, 66, ROW) == Ids.AIR, "queda não corre lateralmente no ar")
    _check(w.get_block(3, 64, ROW) == Ids.FLOW_LAST, "água se espalha ao atingir o piso")
    _drain(w, 64, 67)
    w.free()


func _resume(y: int) -> void:
    var w = _channel(y)
    w.set_block(START + 1, y, ROW, Ids.TALL_GRASS)
    w.set_block(START, y, ROW, Ids.WATER)
    # Publicar de novo o mesmo volume, como ao reabrir uma fonte antes do primeiro passo.
    w._water_pending.clear()
    w._last_focus_chunk = Vector2i.ZERO
    var stored: Dictionary = w.chunks.duplicate()
    w.chunks.clear()
    for key: Vector2i in stored:
        var ch = stored[key]
        ch.open_sources.clear()
        ch.wet_edges.clear()
        ch.build_simulation_index(true)
        w.chunks[key] = Chunk.new(key.x, key.y)
        w._publish_chunk_data(key, w.chunks[key], ch)
    _settle(w, "retomar fonte")
    _check(w.get_block(3, y, ROW) == Ids.FLOW_LAST, "retomar fonte atrás de capim em y=%d" % y)
    _drain(w, y, y)
    w.free()


func _wire() -> void:
    # Instalar rede e oficina reais sem inicializar a cena, câmera ou salvamento.
    var game = load("res://scripts/core/game_world.gd").new()
    var w = _channel(64)
    game.add_child(w)
    game.world = w
    game.energy = game.EnergyWorldScript.new()
    game.add_child(game.energy)
    game.energy.setup(w, {})
    game.industry = game.IndustrialWorldScript.new()
    game.add_child(game.industry)
    game.industry.setup(game, w, game.energy)
    w.water_wash_wire = game._water_wash_wire
    var wire := Vector3i(-3, 64, ROW)
    var cable := Vector3i(-2, 64, ROW)
    var battery := Vector3i(-1, 64, ROW)
    var device := Vector3i(1, 64, ROW)
    w.set_block(wire.x, 64, ROW, Ids.ENERGY_MODULE)
    w.set_block(cable.x, 64, ROW, Ids.SLAB)
    _check(game.industry.register(cable, "cable", 0), "instalar cabo de sinal")
    w.set_block(battery.x, 64, ROW, Ids.ENERGY_MODULE)
    game.energy.cycle(battery)
    game.energy.cycle(battery)
    w.set_block(0, 64, ROW, Ids.SLAB)
    w.set_block(device.x, 64, ROW, Ids.ENERGY_MODULE)
    _check(game.industry.register(device, "switch", 0), "instalar interruptor")
    w.set_block(START, 64, ROW, Ids.WATER)
    _settle(w, "condutores")
    _check(w.get_block(wire.x, 64, ROW) == Ids.FLOW_FIRST and game.energy.role_at(wire) == -1,
        "água substitui o condutor e retira o registro elétrico")
    _check(w.get_block(cable.x, 64, ROW) == Ids.FLOW_FIRST + 1 and game.industry.get_row(cable).is_empty(),
        "água substitui o cabo de sinal e retira o registro industrial")
    _check(game.energy.save_state().nodes.size() == 2 and game.industry.save_state().cells.size() == 1,
        "fio e cabo não reaparecem nos dados de persistência")
    _check(w.get_block(-1, 64, ROW) == Ids.ENERGY_MODULE and game.energy.role_at(battery) == game.EnergyWorldScript.Grid.BATTERY,
        "preservar bateria")
    w.set_block(-1, 64, ROW, Ids.AIR)
    _settle(w, "laje")
    _check(w.get_block(0, 64, ROW) == Ids.SLAB, "preservar laje comum")
    w.set_block(0, 64, ROW, Ids.AIR)
    _settle(w, "interruptor")
    _check(w.get_block(1, 64, ROW) == Ids.ENERGY_MODULE and game.industry.get_row(device).get("kind") == "switch",
        "preservar equipamento que compartilha o bloco do condutor")
    game.free()


func _run() -> void:
    _levels(64, false)
    for y in [64, -12, 160]:
        _levels(y, true)
        _plants(y)
        _resume(y)
    _waterfall()
    _wire()
    print("WATER_RIVERS checks=", checks, " failures=", failures)
    quit(int(failures > 0))
