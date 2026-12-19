extends "res://tools/bench_rust_gallery_events.gd"
## Compara Raízes, Ferrugem e Cristal em blocos realmente gerados, isolando
## a ação do controlador. Não mede geração/streaming do mundo, GPU, RAM
## do processo ou FPS. Execute após importar assets:
## godot --headless -s tools/bench_crystal_cathedral.gd
## A linha de base bffd25b também roda com -- --baseline.
const CRYSTAL_REGION := Vector2i(-4, 3)
const CRYSTAL_FEET := Vector3(-429.5, 9.001, 425.5)
const WHOLE_ROUNDS := 60
const CHUNK_ROUNDS := 40

var _light_nodes_created := 0


## VoxelWorld usa autoloads; carregue a subclasse só após iniciar a árvore.
const INSTRUMENTED_WORLD := """extends "res://scripts/voxel/voxel_world.gd"
var reads := 0
var active_queries := 0
var desired_writes := 0
var lighting_writes := 0

func get_block(x: int, y: int, z: int) -> int:
    reads += 1
    return super.get_block(x, y, z)

func is_simulation_active(x: int, z: int) -> bool:
    active_queries += 1
    return super.is_simulation_active(x, z)

func set_block(_x: int, _y: int, _z: int, _id: int, _before_write: Callable = Callable()) -> bool:
    desired_writes += 1
    return false

func set_lighting(daylight: float, tint: Vector3) -> void:
    lighting_writes += 1
    light_level = daylight
    _last_tint = tint

func set_portable_light(at: Vector3) -> void:
    lighting_writes += 1
    portable_light = at

func stream(key: Vector2i, simulating: bool) -> void:
    chunks[key].simulating = simulating
    if simulating:
        simulation_activated.emit(key)
    else:
        simulation_deactivated.emit(key)

func counters() -> Vector3i:
    return Vector3i(generator.column_reads, reads, active_queries)
"""
var _world_script: GDScript

class CathedralFixture extends Node3D:
    var world: Node
    var player := PlayerFixture.new()
    var hud := self
    var started := true
    var layer: Node3D

    func add_message(_message: String) -> void:
        pass


func _run() -> void:
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD
    if _world_script.reload() != OK:
        push_error("A bancada não pôde instrumentar VoxelWorld")
        quit(1)
        return
    var make: Array = [
        [ROOTS, ROOTS_FEET, "Grutas das Raízes", &"roots", 31, 144],
        [RUST, RUST_FEET, "Galerias Ferruginosas", &"rust", 9, 144],
    ]
    if "--baseline" not in OS.get_cmdline_user_args():
        make.append([CRYSTAL_REGION, CRYSTAL_FEET, "Catedrais de Cristal", &"crystal", 31, 120])
    node_added.connect(_trace_light)
    for scenario: Array in make:
        await _bench(scenario[0], scenario[1], scenario[2], scenario[3], scenario[4], scenario[5])
    node_added.disconnect(_trace_light)
    _check(_light_nodes_created == 0, "nenhum nó Light3D, nem transitório")
    print("CATHEDRAL_SUMMARY new_light_3d=", _light_nodes_created, " failures=", _failures)
    quit(int(_failures != 0))


func _trace_light(node: Node) -> void:
    if node is Light3D:
        _light_nodes_created += 1


func _make_fixture(center: Vector3i) -> CathedralFixture:
    var scene := CathedralFixture.new()
    root.add_child(scene)
    scene.world = _world_script.new()
    scene.add_child(scene.world)
    scene.add_child(scene.player)
    var world := scene.world
    world.set_process(false)
    world.generator = TerrainCounter.new(SEED, 1.0, false, 2)
    world.light_level = 0.75  # Controle conhecido para a API inteira de luminosidade.
    world._last_tint = Vector3(0.78, 0.83, 0.96)
    for x in range((center.x - 21) >> 4, ((center.x + 21) >> 4) + 1):
        for z in range((center.z - 21) >> 4, ((center.z + 21) >> 4) + 1):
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


func _bench(region: Vector2i, feet: Vector3, name: String, theme: StringName, max_reads: int,
        max_triangles: int) -> void:
    var center := Network.center(region.x, region.y, SEED)
    var scene := _make_fixture(center)
    var world := scene.world
    var overlay := scene.layer
    var above := Vector3(center) + Vector3(0.5, 64.0, 0.5)
    scene.player.move(above, true)
    var points := _light_points(world, overlay.plan, Vector3i(feet.floor()))
    var baseline := _lighting(world, points)
    _check(baseline[0][0] == 1 and baseline[1][0] == 7,
        name + " controle de iluminação inteiro real: subterrâneo 1, céu 7")
    var data_before := _terrain_hashes(world)
    var lights_before := _light_nodes_created
    var events := []
    world.lighting_changed.connect(func(_level: float, _tint: Vector3) -> void: events.append("lighting_changed"))
    world.block_changed.connect(func(_at: Vector3i, _old: int, _new: int) -> void: events.append("block_changed"))

    var whole: Array[int] = []
    var delta := Vector3i.ZERO
    var geometry := {}
    for i in WHOLE_ROUNDS + 1:
        var before: Vector3i = world.counters()
        var start := Time.get_ticks_usec()
        scene.player.move(feet)
        var elapsed := Time.get_ticks_usec() - start
        if i == 0:
            delta = world.counters() - before
            geometry = _snapshot(overlay)
        else:
            whole.append(elapsed)
            _check(world.counters() - before == delta, name + " custo de entrada determinístico")
        if i < WHOLE_ROUNDS:
            scene.player.move(above)
            await process_frame
    if geometry.is_empty():
        _check(false, name + " sem malhas nos pés " + str(feet) + ", plano " + str(overlay.plan))
        scene.queue_free()
        await process_frame
        return
    _check(overlay.theme == theme and overlay.local_name() == name and geometry == _snapshot(overlay),
        name + " tema e geometria determinísticos")
    _check(not overlay.is_processing() and not overlay.is_physics_processing(),
        name + " controlador sem processamento a cada quadro")
    var candidates: int = overlay.plan.get("candidates", []).size()
    _check(delta.x == 0 and delta.y > 0 and delta.y <= candidates * max_reads,
        name + " entrada sem replanejar, sonda dentro do limite por candidato")
    _check(overlay.get_child_count() == geometry.size() and geometry.size() <= candidates,
        name + " só um nó de malha por chunk decorado")

    var tris := 0
    var sites := 0
    var materials := {}
    for key: Vector2i in overlay.views:
        var mesh: ArrayMesh = overlay.views[key].mesh
        var marks: Array = overlay.sites_by_chunk[key]
        _check(mesh.get_surface_count() == 1, name + " uma superfície por malha")
        var n := _tris(mesh)
        sites += marks.size()
        tris += n
        _check(n > 0 and n <= marks.size() * max_triangles, name + " teto de triângulos em " + str(key))
        var material := mesh.surface_get_material(0) as StandardMaterial3D
        _check(material != null and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
            name + " malha opaca")
        if material != null:
            if theme == &"crystal":
                _check(not material.emission_enabled, name + " brilho só de pigmento, sem emissão")
            materials[material.get_instance_id()] = true
    _check(sites > 0 and sites <= candidates and materials.size() == 1,
        name + " um material compartilhado e âncoras limitadas aos candidatos")

    var idle_start: Vector3i = world.counters()
    var resources := _resources(overlay)
    for i in 60:
        await process_frame
    var idle: Vector3i = world.counters() - idle_start
    for i in 80:
        scene.player.move(feet + Vector3(float(i & 1) * 0.2, 0.0, 0.0))
    var move: Vector3i = world.counters() - idle_start - idle
    _check(idle == Vector3i.ZERO and move == Vector3i.ZERO and resources == _resources(overlay),
        name + " zero leitura/reconstrução em repouso ou movimento local")

    var lot_total: Array[int] = []
    for key: Vector2i in geometry:
        var chunk_samples: Array[int] = []
        var chunk_delta := Vector3i.ZERO
        for i in CHUNK_ROUNDS + 1:
            world.stream(key, false)
            await process_frame
            var before: Vector3i = world.counters()
            var start := Time.get_ticks_usec()
            world.stream(key, true)
            var elapsed := Time.get_ticks_usec() - start
            if i == 0:
                chunk_delta = world.counters() - before
            else:
                chunk_samples.append(elapsed)
                _check(chunk_delta == world.counters() - before, name + " releitura do lote determinística")
        _check(_snapshot(overlay) == geometry and chunk_delta.x == 0 and chunk_delta.z == 1,
            name + " recarga reconstrói lote idêntico e não consulta outro chunk")
        lot_total.append_array(chunk_samples)
        print("CATHEDRAL_BATCH theme=", theme, " key=", key, " samples=", CHUNK_ROUNDS,
            " sites=", overlay.sites_by_chunk[key].size(), " tris=", geometry[key][0],
            " p50_p95_us=", _percentiles(chunk_samples), " columns_voxels_queries=", chunk_delta)

    var after := _lighting(world, points)
    var invariant: bool = baseline == after and _terrain_hashes(world) == data_before         and world.desired_writes == 0 and world.lighting_writes == 0 and events.is_empty()         and lights_before == _light_nodes_created
    _check(invariant, name + " zero Light3D, mesma luz inteira, mesmos voxels/alturas/tochas")
    print("CATHEDRAL_THEME theme=", theme, " seed=", SEED, " region=", region, " feet=", feet,
        " whole_samples=", WHOLE_ROUNDS, " whole_p50_p95_us=", _percentiles(whole),
        " batch_samples=", lot_total.size(), " batch_p50_p95_us=", _percentiles(lot_total),
        " candidates=", candidates, " sites=", sites, " meshes=", geometry.size(),
        " total_tris=", tris, " surface_hash=", hash(geometry), " entry_columns_voxels_queries=", delta,
        " idle=", idle, " local_move=", move, " integer_light_samples=", points.size(),
        " light_invariant=", invariant, " new_light_3d=", _light_nodes_created - lights_before)
    scene.player.move(above, true)
    await process_frame
    _check(overlay.views.is_empty() and overlay.sites_by_chunk.is_empty() and overlay.get_child_count() == 0,
        name + " saída retira todas as malhas")
    scene.queue_free()
    await process_frame


func _light_points(world: Node, plan: Dictionary, feet: Vector3i) -> Array[Vector3i]:
    var samples: Array[Vector3i] = [feet, Vector3i(feet.x, 127, feet.z)]
    for raw: Variant in plan.get("candidates", []):
        var cell: Vector3i = raw.cell if raw is Dictionary else raw
        for offset: int in [-1, 0, 1, 2, 5]:
            var sample := cell + Vector3i.UP * offset
            if world.chunks.has(Vector2i(sample.x >> 4, sample.z >> 4)):
                samples.append(sample)
    return samples


func _lighting(world: Node, points: Array[Vector3i]) -> Array:
    var data := []
    for cell: Vector3i in points:
        data.append([world.local_light(cell), world.sky_light(cell),
            world.emitter_light(cell), world.allows_hostile_light(cell)])
    data.append([world.light_level, world._last_tint, world.portable_light, world.terrain_revision])
    return data


func _terrain_hashes(world: Node) -> Dictionary:
    var data := {}
    for key: Vector2i in world.chunks:
        var chunk = world.chunks[key]
        data[key] = [hash(chunk.blocks), hash(chunk.top_hard), hash(chunk.top_soft), hash(chunk.torches)]
    return data
