extends SceneTree
## Custo de resolver a decoração em CPU nos blocos reais de uma gruta carregada.
## Não mede geração do mundo, meshing normal, GPU, HD ou FPS.
## Após importar assets: --headless -s tools/bench_root_grotto_events.gd
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const SEED := 1557406479
const REGION := Vector2i(-2, 3)
const ROUNDS := 80
const TRIANGLES_PER_SITE := 144
var chunks := {}
var center := Vector3i.ZERO
var radius := 0
var reads := 0


class WorldFixture extends Node3D:
    signal simulation_activated(key: Vector2i)
    signal simulation_deactivated(key: Vector2i)
    signal block_changed(pos: Vector3i, old_id: int, new_id: int)

    var generator: RefCounted
    var voxels := {}
    var active := {}
    var reads := 0

    func is_simulation_active(x: int, z: int) -> bool:
        return active.has(Vector2i(x >> 4, z >> 4))

    func get_block(x: int, y: int, z: int) -> int:
        reads += 1
        var data: PackedByteArray = voxels.get(Vector2i(x >> 4, z >> 4), PackedByteArray())
        if data.is_empty() or y < 0 or y >= Chunk.HEIGHT:
            return -1
        return data[(x & 15) + ((z & 15) << 4) + (y << 8)]

    func stream(key: Vector2i, enabled: bool) -> void:
        if enabled:
            active[key] = true
            simulation_activated.emit(key)
        else:
            active.erase(key)
            simulation_deactivated.emit(key)

    func edit(pos: Vector3i, value: int) -> void:
        var key := Vector2i(pos.x >> 4, pos.z >> 4)
        var blocks: PackedByteArray = voxels[key]
        var i := (pos.x & 15) + ((pos.z & 15) << 4) + (pos.y << 8)
        var previous: int = blocks[i]
        blocks[i] = value
        voxels[key] = blocks
        block_changed.emit(pos, previous, value)


class PlayerFixture extends Node3D:
    signal moved_cell(pos: Vector3)
    signal teleported(pos: Vector3)


class GameFixture extends Node3D:
    var world := WorldFixture.new()
    var player := PlayerFixture.new()
    var hud := self
    var started := true
    var announcements := 0

    func add_message(_message: String) -> void:
        announcements += 1


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    var planner: Script = load("res://scripts/voxel/root_grotto_plan.gd")
    var anchor: Script = load("res://scripts/voxel/root_grotto_anchor.gd")
    var visual: Script = load("res://scripts/entities/root_grotto_visual.gd")
    if planner == null or anchor == null or visual == null:
        quit(1)
        return
    var generator := Terrain.new(SEED, 1.0, false, 2)
    var layout: Dictionary = planner.call("plan", generator, REGION)
    if layout.is_empty():
        push_error("Gruta positiva ausente na semente de referência")
        quit(1)
        return
    center = layout.center
    radius = layout.radius
    var candidates: Array = layout.candidates
    for x in range((center.x - radius - 1) >> 4, ((center.x + radius + 1) >> 4) + 1):
        for z in range((center.z - radius - 1) >> 4, ((center.z + radius + 1) >> 4) + 1):
            var chunk := Chunk.new(x, z)
            generator.generate_chunk(chunk)
            chunks[Vector2i(x, z)] = chunk.blocks
    var plan_us: Array[int] = []
    var resolve_us: Array[int] = []
    var mesh_us: Array[int] = []
    var read_counts: Array[int] = []
    var found_total := 0
    var built := 0
    var tris_total := 0
    var failures := 0
    var previous := {}
    var query := Callable(self, "_block_at")
    var allowed := Callable(self, "_allowed")
    for i in range(ROUNDS + 1):
        var start := Time.get_ticks_usec()
        var selected: Dictionary = planner.call("plan", generator, REGION)
        var phase1 := Time.get_ticks_usec()
        reads = 0
        var batches := {}
        found_total = 0
        for index in candidates.size():
            var site: Dictionary = anchor.call("find", candidates[index], query, allowed, 2.0, 0.85)
            if site.is_empty():
                continue
            var cell: Vector3i = site.cell
            var key := Vector2i(cell.x >> 4, cell.z >> 4)
            var local := cell - Vector3i(key.x * 16, 0, key.y * 16)
            batches.get_or_add(key, []).append({"cell": local, "support": Vector3i(site.support) - cell, "variant": index % 3})
            found_total += 1
        var phase2 := Time.get_ticks_usec()
        built = 0
        tris_total = 0
        for key: Vector2i in batches:
            var mesh: ArrayMesh = visual.call("build", batches[key])
            if mesh == null or mesh.get_surface_count() != 1:
                failures += 1
                continue
            built += 1
            var count := mesh.surface_get_array_index_len(0)
            var tris := (count if count > 0 else mesh.surface_get_array_len(0)) / 3
            tris_total += tris
            failures += int(tris <= 0 or tris > TRIANGLES_PER_SITE * batches[key].size())
        var phase3 := Time.get_ticks_usec()
        failures += int(selected != layout or reads > candidates.size() * 31 or built != batches.size()
            or found_total > candidates.size())
        if i > 0:
            failures += int(previous != batches)
            plan_us.append(phase1 - start)
            resolve_us.append(phase2 - phase1)
            mesh_us.append(phase3 - phase2)
            read_counts.append(reads)
        previous = batches
    if found_total == 0:
        failures += 1
    print("ROOTS_EVENT seed=", SEED, " region=", REGION, " center=", center, " samples=", ROUNDS,
        " candidates=", candidates.size(), " sites=", found_total, " mesh_count=", built,
        " triangles=", tris_total, " reads_p50_p95=", _percentiles(read_counts),
        " plan_p50_p95_us=", _percentiles(plan_us), " resolve_p50_p95_us=", _percentiles(resolve_us),
        " mesh_p50_p95_us=", _percentiles(mesh_us), " failures=", failures)
    failures += await _exercise_controller(generator)
    quit(int(failures != 0))


func _exercise_controller(generator: RefCounted) -> int:
    var system_path := "res://scripts/systems/root_grotto.gd"
    if not ResourceLoader.exists(system_path):
        push_error("Controlador das grutas ausente")
        return 1
    var scene := GameFixture.new()
    root.add_child(scene)
    scene.add_child(scene.world)
    scene.add_child(scene.player)
    scene.world.voxels = chunks.duplicate()
    scene.world.generator = generator
    for key: Vector2i in chunks:
        scene.world.active[key] = true
    var layer: Node3D = load(system_path).new()
    scene.add_child(layer)
    layer.setup(scene)
    var errors := 0
    var surface := Vector3(center) + Vector3(0.5, 50.0, 0.5)
    scene.player.global_position = surface
    scene.player.teleported.emit(surface)
    errors += int(not layer.views.is_empty() or scene.world.reads != 0)
    var near := Vector3(center) + Vector3(0.5, -9.0, 0.5)
    scene.player.global_position = near
    var start := Time.get_ticks_usec()
    scene.player.moved_cell.emit(near)
    var entry_us := Time.get_ticks_usec() - start
    var after_entry := scene.world.reads
    var before := _ids(layer)
    if before.is_empty():
        push_error("Gruta sem malhas no ponto de referência")
        scene.queue_free()
        return errors + 1
    errors += int(before.size() > 4 or layer.is_processing() or layer.is_physics_processing())
    errors += int(layer.find_children("*", "MeshInstance3D", true, false).size() != before.size())
    for i in 12:
        await process_frame
    var idle_reads := scene.world.reads - after_entry
    var start_motion := Time.get_ticks_usec()
    for i in 80:
        var p := near + Vector3(float(i & 1), 0.0, 0.0)
        scene.player.global_position = p
        scene.player.moved_cell.emit(p)
    var motion_us := Time.get_ticks_usec() - start_motion
    var motion_reads := scene.world.reads - after_entry - idle_reads
    var unchanged := before == _ids(layer)
    errors += int(idle_reads != 0 or motion_reads != 0 or not unchanged)
    var irrelevant := REGION * 8
    scene.world.stream(irrelevant, true)
    scene.world.block_changed.emit(center + Vector3i(12, 0, 12), 0, 1)
    errors += int(before != _ids(layer) or scene.world.reads != after_entry)
    var key: Vector2i = before.keys()[0]
    scene.world.stream(key, false)
    await process_frame
    var without := before.duplicate()
    without.erase(key)
    errors += int(_ids(layer) != without)
    var before_resume := scene.world.reads
    scene.world.stream(key, true)
    var reload_reads := scene.world.reads - before_resume
    var restored := _ids(layer)
    errors += int(restored.size() != before.size() or restored.get(key) == before[key])
    for other in without:
        errors += int(restored.get(other) != without[other])
    var site: Dictionary = layer.sites_by_chunk[key][0]
    scene.world.edit(site.support_cell, 0)
    var after_edit := _ids(layer)
    errors += int(after_edit.get(key, -1) == restored[key])
    for other in without:
        errors += int(after_edit.get(other) != restored[other])
    # Uma edição conhecida na coluna antes de uma sonda não deixa a raiz
    # reaparecer ao recarregar o chunk naquela visita, mesmo restaurando a pedra.
    var next_key: Vector2i = without.keys()[0]
    var next_site: Dictionary = layer.sites_by_chunk[next_key][0]
    var support: Vector3i = next_site.support_cell
    var original := scene.world.get_block(support.x, support.y, support.z)
    scene.world.stream(next_key, false)
    var after_unload := scene.world.reads
    scene.world.edit(support, 0)
    scene.world.edit(support, original)
    var edited_unloaded_reads := scene.world.reads - after_unload
    scene.world.stream(next_key, true)
    var deferred_veto := true
    for reprobe: Dictionary in layer.sites_by_chunk.get(next_key, []):
        if reprobe.support_cell == support:
            deferred_veto = false
    errors += int(edited_unloaded_reads != 0 or not deferred_veto)
    var outside := near + Vector3(26.0, 0.0, 0.0)
    scene.player.global_position = outside
    scene.player.moved_cell.emit(outside)
    await process_frame
    var emptied: bool = (layer.views.is_empty() and layer.sites_by_chunk.is_empty()
        and layer.find_children("*", "MeshInstance3D", true, false).is_empty())
    errors += int(not emptied or scene.announcements != 1)
    print("ROOTS_STREAM initial_meshes=", before.size(), " entry_us=", entry_us,
        " entry_reads=", after_entry, " idle_reads=", idle_reads, " same_zone_move_reads=", motion_reads,
        " move_signals=80 total_us=", motion_us, " same_zone_resources_unchanged=", unchanged,
        " one_chunk_reload_reads=", reload_reads,
        " edited_unloaded_reads=", edited_unloaded_reads, " remembered_edit_veto=", deferred_veto,
        " emptied_on_exit=", emptied, " failures=", errors)
    scene.queue_free()
    await process_frame
    return errors


func _ids(layer: Node3D) -> Dictionary:
    var state := {}
    for key: Vector2i in layer.views:
        var instance: MeshInstance3D = layer.views[key]
        state[key] = [instance.get_instance_id(), instance.mesh.get_instance_id()]
    return state


func _block_at(x: int, y: int, z: int) -> int:
    reads += 1
    if y < 0 or y >= Chunk.HEIGHT:
        return -1
    var blocks: PackedByteArray = chunks.get(Vector2i(x >> 4, z >> 4), PackedByteArray())
    return -1 if blocks.is_empty() else blocks[(x & 15) + ((z & 15) << 4) + (y << 8)]


func _allowed(cell: Vector3i) -> bool:
    var delta := (cell - center).abs()
    return Vector2i(delta.x, delta.z).length_squared() <= radius * radius         and chunks.has(Vector2i(cell.x >> 4, cell.z >> 4))


func _percentiles(samples: Array[int]) -> Array[int]:
    samples.sort()
    return [samples[ceili(samples.size() * 0.5) - 1], samples[ceili(samples.size() * 0.95) - 1]]
