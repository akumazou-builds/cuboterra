extends "res://tools/bench_crystal_cathedral.gd"
## Godot 4.7.2: godot --headless --fixed-fps 60 -s tools/bench_earth_furnace_events.gd
## Exercita sinais reais do controlador sobre chunks naturais, pré-gerados.
## Tempos são de CPU do evento, com base aquecida, não FPS/GPU/HD/RAM.
const FurnaceIds = preload("res://scripts/core/ids.gd")
const Body = preload("res://scripts/voxel/voxel_body.gd")
const BlockKinds = preload("res://scripts/voxel/block_database.gd")
const FURNACE_REGION := Vector2i(-1, 4)
const FURNACE_FEET := Vector3(-94.5, 14.001, 560.5)
const FURNACE_STEP := Vector3.RIGHT
const TRIANGLES_PER_SITE := 136
const FURNACE_NAME := "Fornalhas da Terra"

var _effect_nodes := 0


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD
    if _world_script.reload() != OK:
        quit(1)
        return
    node_added.connect(_trace_furnace)
    await _scenario()
    node_added.disconnect(_trace_furnace)
    _check(_light_nodes_created == 0 and _effect_nodes == 0,
        "Nenhuma luz, timer, emissor de partículas ou áudio, nem nó de colisão")
    print("EARTH_FURNACE_SUMMARY light_nodes=", _light_nodes_created,
        " effects_or_colliders=", _effect_nodes, " failures=", _failures)
    quit(int(_failures != 0))


func _trace_furnace(node: Node) -> void:
    _trace_light(node)
    if (node is Timer or node is GPUParticles3D or node is CPUParticles3D
            or node is AudioStreamPlayer3D or node is CollisionObject3D):
        _effect_nodes += 1


func _scenario() -> void:
    var center := Network.center(FURNACE_REGION.x, FURNACE_REGION.y, SEED)
    # A fixture compartilhada constrói layout2 e não cria o flag dos Lagos.
    var scene := _make_fixture(center)
    var world := scene.world
    var layer := scene.layer
    var feet := FURNACE_FEET
    var above := Vector3(center) + Vector3(0.5, 64.0, 0.5)
    var remote := above + Vector3(128.0, 0.0, 0.0)
    var plan_times: Array[int] = []
    var plan_delta := Vector3i.ZERO
    for i in WHOLE_ROUNDS + 1:
        scene.player.move(remote, true)
        var before: Vector3i = world.counters()
        var start := Time.get_ticks_usec()
        scene.player.move(above, true)
        var took := Time.get_ticks_usec() - start
        if i == 0:
            plan_delta = world.counters() - before
        else:
            plan_times.append(took)
            _check(world.counters() - before == plan_delta, "Plano regional tem custo determinístico")
    _check(layer.region == FURNACE_REGION and layer.theme == &"furnace" and not layer.plan.is_empty(),
        "Semente de referência e layout2 legado encontram Fornalhas: " + str(layer.plan))
    _check(layer.local_name().is_empty() and layer.views.is_empty() and plan_delta.y == 0 and plan_delta.z == 0,
        "Plano regional na superfície sem nome ou malhas e zero leitura de bloco/chunk")
    if layer.plan.is_empty() or layer.theme != &"furnace":
        scene.queue_free()
        await process_frame
        return

    var points := _furnace_light_points(layer.plan, Vector3i(feet.floor()))
    var untouched := _terrain_hashes(world)
    var light_before := _lighting(world, points)
    _check(points.size() == 42 and light_before[0][0] == 1 and light_before[1][0] == 7,
        "42 pontos únicos, incluindo nível 1 dentro e 7 no céu do mesmo salão")
    world._solid_tbl = BlockKinds.SOLID
    var body := Body.new()
    body.pos = feet
    body.move(world, FURNACE_STEP)
    var walkable := body.pos.distance_to(feet + FURNACE_STEP) < 0.005
    _check(walkable and _dry_step(world, feet) and _dry_step(world, feet + FURNACE_STEP),
        "Movimento de uma célula inteira usa dois pés secos sobre pisos reais")
    var block_events: Array[Vector3i] = []
    var light_events: Array[float] = []
    world.block_changed.connect(func(at: Vector3i, _old: int, _new: int) -> void: block_events.append(at))
    world.lighting_changed.connect(func(n: float, _tint: Vector3) -> void: light_events.append(n))

    var entry_times: Array[int] = []
    var entry_delta := Vector3i.ZERO
    var initial := {}
    for i in WHOLE_ROUNDS + 1:
        var before: Vector3i = world.counters()
        var start := Time.get_ticks_usec()
        scene.player.move(feet)
        var took := Time.get_ticks_usec() - start
        if i == 0:
            initial = _snapshot(layer)
            entry_delta = world.counters() - before
        else:
            entry_times.append(took)
            _check(world.counters() - before == entry_delta and _snapshot(layer) == initial,
                "Toda reentrada recompõe a mesma geometria e limita as sondas")
        if i < WHOLE_ROUNDS:
            scene.player.move(above)
            await process_frame
    if initial.is_empty():
        _check(false, "Decoração não entrou nos pés de referência")
        scene.queue_free()
        await process_frame
        return
    var candidates: int = layer.plan.candidates.size()
    _check(layer.local_name() == FURNACE_NAME, "Nome só aparece ao entrar no salão decorado")
    _check(not layer.is_processing() and not layer.is_physics_processing()
        and scene.player.moved_cell.get_connections().size() == 1
        and scene.player.teleported.get_connections().size() == 1,
        "Sem _process/_physics_process e um inscrito para cada evento de jogador")
    _check(entry_delta.x == 0 and entry_delta.y > 0 and entry_delta.y <= candidates * 4
        and entry_delta.z == layer._candidates_by_chunk.size(),
        "Entrada reaproveita plano, até quatro leituras locais por âncora e um check por chunk candidato")

    var sites := 0
    var tris := 0
    var materials := {}
    for key: Vector2i in initial:
        var view: MeshInstance3D = layer.views[key]
        var mesh: ArrayMesh = view.mesh
        var marks: Array = layer.sites_by_chunk[key]
        _check(mesh.get_surface_count() == 1 and mesh.surface_get_array_index_len(0) > 0
            and view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
            "Um lote indexado e sem sombras em " + str(key))
        if mesh.get_surface_count() != 1:
            continue
        var material := mesh.surface_get_material(0) as StandardMaterial3D
        _check(material != null and not material.emission_enabled
            and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
            "Basalto e escória foscos, opacos e sem emitir luz")
        if material != null:
            materials[material.get_instance_id()] = true
        sites += marks.size()
        var n := _tris(mesh)
        tris += n
        _check(n > 0 and n <= marks.size() * TRIANGLES_PER_SITE, "Até 136 triângulos por âncora")
    _check(materials.size() == 1 and layer.get_child_count() == initial.size()
        and sites > 0 and sites <= candidates, "Um material compartilhado, só uma malha por chunk ativo")
    _check(untouched == _terrain_hashes(world) and world.desired_writes == 0 and block_events.is_empty()
        and _lighting(world, points) == light_before and world.lighting_writes == 0 and light_events.is_empty(),
        "Com e sem o lote, 42 valores de luz/spawn e todos os blocos/alturas/tochas iguais no mesmo salão")

    var resources := _resources(layer)
    var before_idle: Vector3i = world.counters()
    for i in 60:
        await process_frame
    var idle: Vector3i = world.counters() - before_idle
    var prior_cell := Vector3i(feet.floor())
    var actual_moves := 0
    for i in 80:
        var next := feet + FURNACE_STEP * float(1 - (i & 1))
        var cell := Vector3i(next.floor())
        actual_moves += int(prior_cell != cell)
        scene.player.move(next)
        prior_cell = cell
    var moved: Vector3i = world.counters() - before_idle - idle
    _check(actual_moves == 80 and idle == Vector3i.ZERO and moved == Vector3i.ZERO
        and resources == _resources(layer),
        "60 quadros em repouso e 80 mudanças reais de célula sem coluna, voxel ou rebuild")

    var batch_times: Array[int] = []
    for key: Vector2i in initial:
        var batch_delta := Vector3i.ZERO
        var sample: Array[int] = []
        var unchanged := _resources(layer)
        for i in CHUNK_ROUNDS + 1:
            world.stream(key, false)
            await process_frame
            _check(not layer.views.has(key) and not layer.sites_by_chunk.has(key),
                "Desativar o chunk remove sua malha e dados locais")
            var before: Vector3i = world.counters()
            var start := Time.get_ticks_usec()
            world.stream(key, true)
            var took := Time.get_ticks_usec() - start
            if i == 0:
                batch_delta = world.counters() - before
            else:
                sample.append(took)
                _check(world.counters() - before == batch_delta, "Custo de lote idêntico em toda reativação")
        _check(_snapshot(layer) == initial and _same_other_chunks(unchanged, _resources(layer), key),
            "Reativar reconstrói só o lote correspondente com a mesma malha")
        _check(batch_delta.x == 0 and batch_delta.y <= 4 * layer._candidates_by_chunk[key].size()
            and batch_delta.z == 1, "Reativação consulta só o próprio chunk e seus apoios")
        batch_times.append_array(sample)
        print("EARTH_FURNACE_BATCH key=", key, " triangles=", initial[key][0],
            " p50_p95_us=", _percentiles(sample), " columns_reads_readiness=", batch_delta)

    await _verify_edits(scene, feet, above, initial)
    _check(untouched == _terrain_hashes(world) and world.desired_writes == 0
        and _lighting(world, points) == light_before and world.lighting_writes == 0 and light_events.is_empty(),
        "Restaurar as alterações artificiais deixa terrain hash, luz e spawn idênticos")
    scene.player.move(above, true)
    await process_frame
    _check(layer.views.is_empty() and layer.sites_by_chunk.is_empty()
        and layer.get_child_count() == 0 and layer.local_name().is_empty(),
        "Saída remove todos os lotes e nome local")
    print("EARTH_FURNACE_METRICS seed=", SEED, " region=", FURNACE_REGION, " feet=", feet,
        " plan_p50_p95_us=", _percentiles(plan_times), " plan_columns_reads_readiness=", plan_delta,
        " entry_samples=", entry_times.size(), " entry_p50_p95_us=", _percentiles(entry_times),
        " entry_columns_reads_readiness=", entry_delta,
        " batch_samples=", batch_times.size(), " batch_p50_p95_us=", _percentiles(batch_times),
        " candidates=", candidates, " sites=", sites, " meshes=", initial.size(),
        " total_triangles=", tris, " geom_hash=", hash(initial), " idle=", idle, " local_moves=", actual_moves,
        " local_reads=", moved, " integer_lighting_spawn_samples=", points.size(), " synthetic_edits=",
        block_events.size(), " ambient_writes=", world.desired_writes, " lights_writes=", world.lighting_writes)
    scene.queue_free()
    await process_frame


func _dry_step(world: Node, feet: Vector3) -> bool:
    var floor_at := Vector3i(feet.floor()) - Vector3i.UP
    return (BlockKinds.is_solid_block(world.get_block(floor_at.x, floor_at.y, floor_at.z))
        and world.get_block(floor_at.x, floor_at.y + 1, floor_at.z) == FurnaceIds.AIR
        and world.get_block(floor_at.x, floor_at.y + 2, floor_at.z) == FurnaceIds.AIR)


func _furnace_light_points(plan: Dictionary, feet: Vector3i) -> Array[Vector3i]:
    var samples: Array[Vector3i] = [feet, Vector3i(feet.x, 127, feet.z)]
    for raw: Dictionary in plan.candidates:
        for value: Vector3i in [raw.support, raw.cell, raw.cell + Vector3i.UP, raw.cell + Vector3i.UP * 2]:
            if value not in samples and samples.size() < 42:
                samples.append(value)
    for x in range(-4, 5):
        for z in range(-4, 5):
            var pos := feet + Vector3i(x, 0, z)
            if pos not in samples and samples.size() < 42:
                samples.append(pos)
    return samples


func _verify_edits(scene: CathedralFixture, feet: Vector3, above: Vector3, expected: Dictionary) -> void:
    var world := scene.world
    var layer := scene.layer
    var key: Vector2i = expected.keys()[0]
    var mark: Dictionary = layer.sites_by_chunk[key][0]
    var support: Vector3i = mark.support_cell
    var placed_air: Vector3i = support + Vector3i.UP * 3
    var unrelated := support + Vector3i.UP * 4
    # Controle: alterações fora das quatro dependências não disparam o lote,
    # mesmo na mesma coluna.
    var before: Vector3i = world.counters()
    var stable := _resources(layer)
    world.block_changed.emit(unrelated, FurnaceIds.STONE, FurnaceIds.AIR)
    world.block_changed.emit(support, FurnaceIds.STONE, FurnaceIds.STONE)
    _check(before == world.counters() and stable == _resources(layer),
        "Editar fora das quatro células ou notificar mesmo ID não reativa o lote")
    var edit_delta := Vector3i.ZERO
    for target: Vector3i in [support, placed_air]:
        var replacement: int = FurnaceIds.AIR if target == support else FurnaceIds.STONE
        stable = _resources(layer)
        before = world.counters()
        var old := _edit(world, target, replacement)
        edit_delta = world.counters() - before
        _check(edit_delta.x == 0 and edit_delta.y <= 4 * layer._candidates_by_chunk[key].size() and edit_delta.z == 1,
            "Um edit de apoio/folga avalia somente sondas do chunk proprietário")
        _check(old != replacement and _snapshot(layer).get(key) != expected[key]
            and _same_other_chunks(stable, _resources(layer), key),
            "Mineração do piso ou ocupar o terceiro voxel retira só o lote afetado")
        var edited_geometry := _snapshot(layer)
        scene.player.move(above, true)
        await process_frame
        scene.player.move(feet, true)
        _check(_snapshot(layer) == edited_geometry, "Reentrada não migra chaminé para outro bloco de apoio")
        _edit(world, target, old)
        _check(_snapshot(layer) == expected, "Restaurar piso/folga reproduz o hash da malha original")
        await process_frame
    print("EARTH_FURNACE_EDITS support=", support, " top_air=", placed_air,
        " unrelated_zero=true edit_columns_reads_readiness=", edit_delta)


func _edit(world: Node, at: Vector3i, id: int) -> int:
    # Injeção de fixture: imita somente a alteração já concluída e seu sinal,
    # sem executar edit real em save nem medir recomputações próprias do terreno.
    var chunk = world.chunks[Vector2i(at.x >> 4, at.z >> 4)]
    var index := (at.x & 15) + ((at.z & 15) << 4) + (at.y << 8)
    var old: int = chunk.blocks[index]
    chunk.blocks[index] = id
    world.block_changed.emit(at, old, id)
    return old
