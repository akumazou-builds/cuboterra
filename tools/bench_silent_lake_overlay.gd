extends "res://tools/bench_crystal_cathedral.gd"
## Decoração comparada com ela mesma desligada no MESMO lago novo/já molhado.
## Mede o controlador de cena em CPU, não água simulada, GPU, RAM ou FPS.
const LAKE_REGION := Vector2i(6, -1)
const LAKE_FEET := Vector3(824.5, 8.001, -41.5)
var _timers_or_particles := 0
var _water_sample_count := 0


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD
    if _world_script.reload() != OK:
        quit(1)
        return
    node_added.connect(_trace_lake)
    await _bench(LAKE_REGION, LAKE_FEET, "Lagos do Silêncio", &"lake", 4, 166)
    await _verify_watch()
    node_added.disconnect(_trace_lake)
    _check(_light_nodes_created == 0 and _timers_or_particles == 0 and _water_sample_count > 0,
        "fixture realmente molhada; sem luzes, partículas nem timers de decoração")
    print("SILENT_LAKE_OVERLAY_SUMMARY water_light_samples=", _water_sample_count,
        " lights=", _light_nodes_created, " timers_particles=", _timers_or_particles, " failures=", _failures)
    quit(int(_failures != 0))


func _trace_lake(node: Node) -> void:
    _trace_light(node)
    if node is Timer or node is GPUParticles3D or node is CPUParticles3D:
        _timers_or_particles += 1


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
    world.light_level = 0.75
    for x in range((center.x - 20) >> 4, ((center.x + 20) >> 4) + 1):
        for z in range((center.z - 20) >> 4, ((center.z + 20) >> 4) + 1):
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


func _light_points(world: Node, plan: Dictionary, feet: Vector3i) -> Array[Vector3i]:
    var samples: Array[Vector3i] = [feet, Vector3i(feet.x, 127, feet.z)]
    for raw: Dictionary in plan.get("candidates", []):
        for cell: Vector3i in [raw.cell, raw.water, Vector3i(raw.water) - Vector3i.UP]:
            if cell not in samples and samples.size() < 42:
                samples.append(cell)
    var lake: Vector3i = plan.get("lake_center", feet)
    for z in range(-3, 4):
        for x in range(-4, 5):
            var cell := lake + Vector3i(x, -1, z)
            if cell not in samples and samples.size() < 42:
                samples.append(cell)
    for cell: Vector3i in samples:
        _water_sample_count += int(preload("res://scripts/core/ids.gd").is_water(world.get_block(cell.x, cell.y, cell.z)))
    _check(samples.size() == 42 and _water_sample_count > 0, "42 amostras incluindo água e margem")
    return samples


func _verify_watch() -> void:
    var center := Network.center(LAKE_REGION.x, LAKE_REGION.y, SEED)
    var scene := _make_fixture(center)
    scene.player.move(LAKE_FEET, true)
    var layer := scene.layer
    if layer.views.is_empty():
        _check(false, "não há lote para verificar edição local")
        scene.queue_free()
        return
    var initial := _snapshot(layer)
    var key: Vector2i = initial.keys()[0]
    var mark: Dictionary = layer.sites_by_chunk[key][0]
    var water: Vector3i = mark.dependencies[3]
    var source_key := Vector2i(water.x >> 4, water.z >> 4)
    var chunk = scene.world.chunks[source_key]
    var i := (water.x & 15) + ((water.z & 15) << 4) + (water.y << 8)
    var old: int = chunk.blocks[i]
    var before := _resources(layer)
    var counters_before: Vector3i = scene.world.counters()
    chunk.blocks[i] = 0
    scene.world.block_changed.emit(water, old, 0)
    var delta: Vector3i = scene.world.counters() - counters_before
    _check(preload("res://scripts/core/ids.gd").is_water(old) and _snapshot(layer).get(key) != initial[key]
        and _same_other_chunks(before, _resources(layer), key),
        "perder a água retira a decoração afetada, sem reconstruir vizinhos")
    chunk.blocks[i] = old
    scene.world.block_changed.emit(water, 0, old)
    _check(_snapshot(layer) == initial, "água restaurada gera novamente a mesma decoração")
    print("SILENT_LAKE_OVERLAY_WATCH cell=", water, " local_chunk=", key, " edit_queries=", delta)
    scene.queue_free()
    await process_frame
