extends "res://tools/bench_crystal_cathedral.gd"
## Godot 4.7.2. Compara CPU de eventos locais, não streaming, HD, GPU, FPS.
## godot --headless --fixed-fps 60 -s tools/bench_lumelia.gd
## -- --existing compara só os seis salões anteriores, inclusive na base.
const LumeliaIds = preload("res://scripts/core/ids.gd")
const LumeliaBody = preload("res://scripts/voxel/voxel_body.gd")
const LumeliaBlocks = preload("res://scripts/voxel/block_database.gd")
const ChunkStorageForLumelia = preload("res://scripts/voxel/chunk_storage.gd")
const GARDEN_REF := Vector2i(0, 1)
const GARDEN_ENTRY := Vector3(39.5, 15.001, 202.5)
const FURNACE_REF := Vector2i(-1, 4)
const FURNACE_ENTRY := Vector3(-94.5, 14.001, 560.5)
const LAKE_REF := Vector2i(6, -1)
const LAKE_ENTRY := Vector3(824.5, 8.001, -41.5)
const LUMELIA_REF := Vector2i(-4, 2)
const LUMELIA_ENTRY := Vector3(-469.5, 9.001, 321.5)
const LUMELIA_STEP := Vector3.BACK
const LUMELIA_NAME := "Jardins de Lumélia"
const LUMELIA_TRIS_PER_MARK := 224
const LUMELIA_MESH_LIMIT := 3
const LUMELIA_LOAD_ROUNDS := 35

var _unexpected := 0


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD
    if _world_script.reload() != OK:
        quit(1)
        return
    node_added.connect(_trace_lumelia)
    if "--existing" in OS.get_cmdline_user_args():
        await _existing_six()
    else:
        await _lumelia_scenario()
        await _no_lumelia_trial()
    node_added.disconnect(_trace_lumelia)
    _check(_light_nodes_created == 0 and _unexpected == 0,
        "Sem novos Light3D, timers, partículas ou corpos de colisão, mesmo temporários")
    print("LUMELIA_BENCH_SUMMARY lights=", _light_nodes_created, " effects_bodies=", _unexpected,
        " failures=", _failures)
    quit(int(_failures != 0))


func _trace_lumelia(node: Node) -> void:
    _trace_light(node)
    if node is Timer or node is GPUParticles3D or node is CPUParticles3D or node is CollisionObject3D:
        _unexpected += 1


func _make_fixture(center: Vector3i) -> CathedralFixture:
    var scene := CathedralFixture.new()
    root.add_child(scene)
    scene.world = _world_script.new()
    scene.add_child(scene.world)
    scene.add_child(scene.player)
    var world := scene.world
    world.set_process(false)
    world.generator = TerrainCounter.new(SEED, 1.0, false, 2, 1)
    world.cave_layout = 2
    world.seed_value = SEED
    world.light_level = 0.75
    world._last_tint = Vector3(0.78, 0.83, 0.96)
    world._solid_tbl = LumeliaBlocks.SOLID
    for x in range((center.x - 22) >> 4, ((center.x + 22) >> 4) + 1):
        for z in range((center.z - 22) >> 4, ((center.z + 22) >> 4) + 1):
            var chunk := Chunk.new(x, z)
            world.generator.generate_chunk(chunk)
            chunk.compute_heights()
            chunk.scan_torches()
            chunk.state = 1
            chunk.simulating = true
            world.chunks[Vector2i(x, z)] = chunk
    scene.layer = Controller.new()
    scene.add_child(scene.layer)
    scene.layer.setup(scene)
    return scene


func _existing_six() -> void:
    var scenarios := [
        [ROOTS, ROOTS_FEET, &"roots"],
        [RUST, RUST_FEET, &"rust"],
        [CRYSTAL_REGION, CRYSTAL_FEET, &"crystal"],
        [LAKE_REF, LAKE_ENTRY, &"lake"],
        [FURNACE_REF, FURNACE_ENTRY, &"furnace"],
        [GARDEN_REF, GARDEN_ENTRY, &"garden"],
    ]
    for spec: Array in scenarios:
        var region: Vector2i = spec[0]
        var at: Vector3 = spec[1]
        var theme: StringName = spec[2]
        var center := Network.center(region.x, region.y, SEED)
        var scene := _make_fixture(center)
        var world := scene.world
        var layer := scene.layer
        var above := Vector3(center) + Vector3(0.5, 64.0, 0.5)
        scene.player.move(above, true)
        var points := _snap_points(layer.plan, at)
        var light := _lighting(world, points)
        var terrain := _terrain_hashes(world)
        var before: Vector3i = world.counters()
        scene.player.move(at)
        var delta: Vector3i = world.counters() - before
        var geometry := _snapshot(layer)
        var ids := _resources(layer)
        var quiet: Vector3i = world.counters()
        for _i in 30:
            await process_frame
        _check(layer.theme == theme and not layer.local_name().is_empty() and not geometry.is_empty()
            and points.size() == 42 and quiet == world.counters() and ids == _resources(layer)
            and _lighting(world, points) == light and _terrain_hashes(world) == terrain
            and world.desired_writes == 0 and world.lighting_writes == 0,
            "Tema, lote e dados anteriores preservados: " + String(theme))
        var sites := 0
        var triangles := 0
        for key: Vector2i in geometry:
            sites += layer.sites_by_chunk[key].size()
            triangles += int(geometry[key][0])
        print("LUMELIA_EXISTING theme=", theme, " region=", region, " name=", layer.local_name(),
            " geometry=", hash(geometry), " light=", hash(light), " terrain=", hash(terrain),
            " sites=", sites, " meshes=", geometry.size(), " tris=", triangles, " columns_voxel_active=", delta)
        scene.player.move(above, true)
        await process_frame
        _check(layer.views.is_empty() and layer.get_child_count() == 0, "Sem deixar lotes após sair de " + String(theme))
        scene.queue_free()
        await process_frame


func _lumelia_scenario() -> void:
    var center := Network.center(LUMELIA_REF.x, LUMELIA_REF.y, SEED)
    var scene := _make_fixture(center)
    var world := scene.world
    var layer := scene.layer
    var above := Vector3(center) + Vector3(0.5, 64.0, 0.5)
    var far := above + Vector3.LEFT * 128.0
    var before_plan: Vector3i = world.counters()
    scene.player.move(above, true)
    var plan_delta: Vector3i = world.counters() - before_plan
    _check(layer.theme == &"lumelia" and layer.region == LUMELIA_REF and not layer.plan.is_empty(),
        "Tema natural de Lumélia na semente de referência: " + str(layer.plan))
    _check(layer.views.is_empty() and layer.local_name().is_empty() and plan_delta.y == 0 and plan_delta.z == 0,
        "Superfície pode planejar colunas, mas não mostra props/leitura de voxel ou readiness")
    if layer.theme != &"lumelia" or layer.plan.is_empty():
        scene.queue_free()
        await process_frame
        return
    var light_points := _snap_points(layer.plan, LUMELIA_ENTRY)
    var before_lights := _lighting(world, light_points)
    var before_hashes := _terrain_hashes(world)
    var block_events: Array[Vector3i] = []
    var light_events: Array[float] = []
    world.block_changed.connect(func(p: Vector3i, _old: int, _id: int) -> void: block_events.append(p))
    world.lighting_changed.connect(func(level: float, _tint: Vector3) -> void: light_events.append(level))
    var entry_delta := Vector3i.ZERO
    var original := {}
    var samples: Array[int] = []
    for i in LUMELIA_LOAD_ROUNDS + 1:
        var previous: Vector3i = world.counters()
        var start := Time.get_ticks_usec()
        scene.player.move(LUMELIA_ENTRY)
        var elapsed := Time.get_ticks_usec() - start
        if i == 0:
            entry_delta = world.counters() - previous
            original = _snapshot(layer)
        else:
            samples.append(elapsed)
            _check(original == _snapshot(layer) and entry_delta == world.counters() - previous,
                "Reentrada reproduz a mesma geometria e o custo limitado")
        if i < LUMELIA_LOAD_ROUNDS:
            scene.player.move(above)
            await process_frame
            _check(layer.views.is_empty() and layer.get_child_count() == 0, "Sem props ao sair da janela")
    if original.is_empty():
        _check(false, "Lumélia não mostra props nos pés confirmados")
        scene.queue_free()
        await process_frame
        return
    var count: int = layer.plan.candidates.size()
    _check(layer.local_name() == LUMELIA_NAME and not layer.is_processing() and not layer.is_physics_processing()
        and entry_delta.x == 0 and entry_delta.y > 0 and entry_delta.y <= count * 4
        and entry_delta.z <= count + layer._candidates_by_chunk.size(),
        "Sonda limitada sem replanejamento no interior; nenhum processo por quadro")
    var budget := _budget(layer)
    _check(block_events.is_empty() and light_events.is_empty() and world.desired_writes == 0
        and world.lighting_writes == 0 and _terrain_hashes(world) == before_hashes
        and light_points.size() == 42 and before_lights == _lighting(world, light_points),
        "Mesma caverna com/sem visual: 42 pontos de luz/spawn, chunks, alturas e tochas intocados")

    var body := LumeliaBody.new()
    body.pos = LUMELIA_ENTRY
    body.move(world, LUMELIA_STEP)
    var across := body.pos.distance_to(LUMELIA_ENTRY + LUMELIA_STEP) < 0.003
    body.move(world, Vector3.DOWN * 0.05)
    _check(across and body.on_floor, "Passos alternam duas células adjacentes sobre terreno original caminhável")
    var stable := _resources(layer)
    var idle_start: Vector3i = world.counters()
    for _i in 60:
        await process_frame
    var idle: Vector3i = world.counters() - idle_start
    for i in 80:
        scene.player.move(LUMELIA_ENTRY + LUMELIA_STEP * float(1 - (i & 1)))
    var walk: Vector3i = world.counters() - idle_start - idle
    _check(idle == Vector3i.ZERO and walk == Vector3i.ZERO and stable == _resources(layer),
        "Zero consulta/rebuild em 60 quadros de repouso e 80 mudanças completas de célula")
    var event_reads := await _support_roundtrip(scene, original, far)
    _check(before_hashes == _terrain_hashes(world) and before_lights == _lighting(world, light_points)
        and world.desired_writes == 0 and world.lighting_writes == 0 and light_events.is_empty(),
        "Mesmo após eventos/reentrada, edição sintética restaurada deixa bytes da caverna iguais")
    scene.player.move(far, true)
    await process_frame
    _check(layer.views.is_empty() and layer.get_child_count() == 0 and layer.local_name().is_empty(),
        "Sair da região remove todo prop e nome local")
    scene.player.move(above, true)
    scene.player.move(LUMELIA_ENTRY)
    _check(_snapshot(layer) == original, "Voltar da região vizinha repõe a mesma geometria")
    print("LUMELIA_METRICS seed=", SEED, " region=", LUMELIA_REF, " feet=", LUMELIA_ENTRY, " budget=", budget,
        " geometry_hash=", hash(original), " plan_cols_voxels_readiness=", plan_delta,
        " entry_p50_p95_us=", _percentiles(samples), " entry_cols_voxels_readiness=", entry_delta,
        " idle=", idle, " walk=", walk, " light_points=", light_points.size(),
        " support_event=", event_reads, " injected_events=", block_events.size(), " visual_terrain_writes=", world.desired_writes)
    scene.queue_free()
    await process_frame


func _budget(layer: Node3D) -> Dictionary:
    var triangles := 0
    var marks := 0
    var materials := {}
    for key: Vector2i in layer.views:
        var view: MeshInstance3D = layer.views[key]
        var mesh: ArrayMesh = view.mesh
        var count: int = layer.sites_by_chunk[key].size()
        _check(mesh.get_surface_count() == 1 and mesh.surface_get_array_index_len(0) > 0
            and view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
            "1 superfície indexada sem sombras por chunk")
        if mesh.get_surface_count() != 1:
            continue
        var material := mesh.surface_get_material(0) as StandardMaterial3D
        _check(material != null and not material.emission_enabled
            and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
            "Material decorativo opaco e sem emissão")
        if material != null:
            materials[material.get_instance_id()] = true
        var n := _tris(mesh)
        _check(n > 0 and n <= count * LUMELIA_TRIS_PER_MARK, "Teto de triângulos por marca")
        marks += count
        triangles += n
    _check(layer.views.size() <= LUMELIA_MESH_LIMIT and layer.get_child_count() == layer.views.size()
        and marks > 0 and marks <= layer.plan.candidates.size() and triangles <= 1200 and materials.size() == 1,
        "Até três lotes estáticos, um por chunk e um material compartilhado")
    return {"marks": marks, "meshes": layer.views.size(), "triangles": triangles, "materials": materials.size()}


func _snap_points(plan: Dictionary, feet: Vector3) -> Array[Vector3i]:
    var at := Vector3i(feet.floor())
    var samples: Array[Vector3i] = [at, Vector3i(at.x, 127, at.z)]
    for site: Variant in plan.get("candidates", []):
        var cell: Vector3i = site.cell if site is Dictionary else site
        for y: int in [-1, 0, 1, 2]:
            var p := cell + Vector3i.UP * y
            if p not in samples and samples.size() < 42:
                samples.append(p)
    for x in range(-4, 5):
        for z in range(-4, 5):
            var p := at + Vector3i(x, 0, z)
            if p not in samples and samples.size() < 42:
                samples.append(p)
    return samples


func _support_roundtrip(scene: CathedralFixture, original: Dictionary, far: Vector3) -> Vector3i:
    var world := scene.world
    var layer := scene.layer
    var key: Vector2i = original.keys()[0]
    var mark: Dictionary = layer.sites_by_chunk[key][0]
    var support: Vector3i = mark.support_cell
    var irrelevant: Vector3i = support + Vector3i.UP * 4
    var stable := _resources(layer)
    var n: Vector3i = world.counters()
    world.block_changed.emit(irrelevant, LumeliaIds.STONE, LumeliaIds.AIR)
    world.block_changed.emit(support, LumeliaIds.STONE, LumeliaIds.STONE)
    _check(n == world.counters() and stable == _resources(layer),
        "Evento fora das células dependentes e no-op não consultam nem refazem lote")
    var old := _inject_edit(world, support, LumeliaIds.AIR)
    var delta: Vector3i = world.counters() - n
    var modified := _snapshot(layer)
    _check(old != LumeliaIds.AIR and modified.get(key) != original[key]
        and _same_other_chunks(stable, _resources(layer), key)
        and delta.x == 0 and delta.y > 0 and delta.y <= 4 * layer._candidates_by_chunk[key].size()
        and delta.z <= 1 + layer._candidates_by_chunk[key].size(),
        "Mineração do apoio só invalida o lote que depende dele; outros conservam recurso")
    scene.player.move(far, true)
    await process_frame
    scene.player.move(LUMELIA_ENTRY, true)
    _check(_snapshot(layer) == modified, "Volta sem procurar outro apoio ou reassentar em bloco vizinho")
    _inject_edit(world, support, old)
    await process_frame
    _check(_snapshot(layer) == original, "Restaurar o apoio reproduz todos os hashes de geometria")
    stable = _resources(layer)
    world.stream(key, false)
    await process_frame
    _check(not layer.views.has(key) and _same_other_chunks(stable, _resources(layer), key),
        "Desativação remove apenas o lote despronto")
    world.stream(key, true)
    _check(_snapshot(layer) == original and _same_other_chunks(stable, _resources(layer), key),
        "Reativação reconstrói apenas o lote idêntico")
    return delta


func _inject_edit(world: Node, at: Vector3i, new_id: int) -> int:
    var chunk = world.chunks[Vector2i(at.x >> 4, at.z >> 4)]
    var index := (at.x & 15) + ((at.z & 15) << 4) + (at.y << 8)
    var old: int = chunk.blocks[index]
    chunk.blocks[index] = new_id
    world.block_changed.emit(at, old, new_id)
    return old


func _no_lumelia_trial() -> void:
    var center := Network.center(LUMELIA_REF.x, LUMELIA_REF.y, SEED)
    var scene := _make_fixture(center)
    var world := scene.world
    world._chunk_format = ChunkStorageForLumelia.FORMAT_CBT2
    var initial := _terrain_hashes(world)
    scene.player.move(LUMELIA_ENTRY, true)
    await process_frame
    _check(scene.layer.theme != &"lumelia" and scene.layer.local_name().is_empty()
        and scene.layer.views.is_empty() and _terrain_hashes(world) == initial
        and world.desired_writes == 0, "Lumélia não altera nem enfeita o trial CBT2")
    scene.queue_free()
    await process_frame
