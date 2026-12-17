extends SceneTree
## CPU local do controlador, com chunks reais pré-gerados e sinais reproduzíveis.
## Não mede a geração dos chunks, FPS, GPU, HD ou uso de memória do processo.
## Execute depois de importar assets: godot --headless -s tools/bench_rust_gallery_events.gd
## Para obter a linha de base da Gruta em 7940a02: adicione -- --roots-only.
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Network = preload("res://scripts/voxel/cave_network.gd")
const Controller = preload("res://scripts/systems/root_grotto.gd")
const SEED := 1557406479
const ROOTS := Vector2i(-2, 3)
const RUST := Vector2i(-2, 4)
const ROOTS_FEET := Vector3(-211.5, 14.001, 442.5)
# Último passo seco da rota da Mina observada em (-2, 4).
const RUST_FEET := Vector3(-194.5, 10.001, 568.5)
const ROUNDS := 60
const MAX_SITES := 8
const MAX_TRIS_PER_SITE := 144

var _failures := 0


class TerrainCounter extends "res://scripts/voxel/terrain_generator.gd":
    var column_reads := 0

    func column(x: int, z: int) -> Vector2i:
        column_reads += 1
        return super.column(x, z)


class WorldFixture extends Node3D:
    signal simulation_activated(key: Vector2i)
    signal simulation_deactivated(key: Vector2i)
    signal block_changed(pos: Vector3i, old_id: int, new_id: int)

    var generator: TerrainCounter
    var voxels := {}
    var active := {}
    var reads := 0
    var active_queries := 0

    func is_simulation_active(x: int, z: int) -> bool:
        active_queries += 1
        return active.has(Vector2i(x >> 4, z >> 4))

    func get_block(x: int, y: int, z: int) -> int:
        reads += 1
        var key := Vector2i(x >> 4, z >> 4)
        if not active.has(key) or not voxels.has(key) or y < 0 or y >= Chunk.HEIGHT:
            return -1
        var blocks: PackedByteArray = voxels[key]
        return blocks[(x & 15) + ((z & 15) << 4) + (y << 8)]

    func stream(key: Vector2i, enabled: bool) -> void:
        if enabled:
            active[key] = true
            simulation_activated.emit(key)
        else:
            active.erase(key)
            simulation_deactivated.emit(key)

    func edit(pos: Vector3i, value: int) -> void:
        var key := Vector2i(pos.x >> 4, pos.z >> 4)
        var data: PackedByteArray = voxels[key]
        var i := (pos.x & 15) + ((pos.z & 15) << 4) + (pos.y << 8)
        var previous := int(data[i])
        data[i] = value
        voxels[key] = data
        block_changed.emit(pos, previous, value)

    func counters() -> Vector3i:
        return Vector3i(generator.column_reads, reads, active_queries)


class PlayerFixture extends Node3D:
    signal moved_cell(pos: Vector3)
    signal teleported(pos: Vector3)

    func move(p: Vector3, teleport: bool = false) -> void:
        global_position = p
        if teleport:
            teleported.emit(p)
        else:
            moved_cell.emit(p)


class GameFixture extends Node3D:
    var world := WorldFixture.new()
    var player := PlayerFixture.new()
    var hud := self
    var started := true
    var layer: Node3D
    var roots_events := Vector2i.ZERO

    func entered(_region: Vector2i, _plan: Dictionary) -> void:
        roots_events.x += 1

    func exited() -> void:
        roots_events.y += 1

    func add_message(_line: String) -> void:
        pass


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    var roots_only := "--roots-only" in OS.get_cmdline_user_args()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    var scene := GameFixture.new()
    root.add_child(scene)
    scene.add_child(scene.world)
    scene.add_child(scene.player)
    scene.world.generator = TerrainCounter.new(SEED, 1.0, false, 2)
    var root_center := Network.center(ROOTS.x, ROOTS.y, SEED)
    var rust_center := Network.center(RUST.x, RUST.y, SEED)
    _generate(scene.world, root_center)
    if not roots_only:
        _generate(scene.world, rust_center)
    scene.layer = Controller.new()
    scene.add_child(scene.layer)
    scene.layer.setup(scene)
    scene.layer.interior_entered.connect(scene.entered)
    scene.layer.interior_exited.connect(scene.exited)
    _check(not scene.layer.is_processing() and not scene.layer.is_physics_processing(),
        "overlay sem _process e _physics_process")
    _check(scene.player.moved_cell.get_connections().size() == 1
        and scene.player.teleported.get_connections().size() == 1
        and scene.world.simulation_activated.get_connections().size() == 1
        and scene.world.simulation_deactivated.get_connections().size() == 1
        and scene.world.block_changed.get_connections().size() == 1,
        "um listener por sinal")
    var baseline := await _exercise(scene, root_center, ROOTS_FEET, "Grutas das Raízes", false)
    if not roots_only:
        await _exercise(scene, rust_center, RUST_FEET, "Galerias Ferruginosas", true)
        scene.player.move(ROOTS_FEET, true)
        await process_frame
        _check(_snapshot(scene.layer) == baseline, "alternar Ferruginosas → Grutas devolve a mesma geometria")
    scene.player.move(ROOTS_FEET + Vector3.UP * 64.0)
    await process_frame
    _check(scene.layer.views.is_empty() and scene.layer.sites_by_chunk.is_empty()
        and scene.layer.get_child_count() == 0, "saída não deixa decoração ou filhos")
    scene.queue_free()
    await process_frame
    print("GALLERY_EVENT_SUMMARY failures=", _failures)
    quit(int(_failures != 0))


func _generate(world: WorldFixture, center: Vector3i) -> void:
    # A borda extra deixa as sondas de suporte cruzarem a costura natural.
    for x in range((center.x - 18) >> 4, ((center.x + 18) >> 4) + 1):
        for z in range((center.z - 18) >> 4, ((center.z + 18) >> 4) + 1):
            var key := Vector2i(x, z)
            if world.voxels.has(key):
                continue
            var chunk := Chunk.new(x, z)
            world.generator.generate_chunk(chunk)
            world.voxels[key] = chunk.blocks
            world.active[key] = true


func _exercise(scene: GameFixture, center: Vector3i, entry: Vector3, name: String, is_rust: bool) -> Dictionary:
    var world := scene.world
    var layer := scene.layer
    var above := Vector3(center) + Vector3(0.5, 64.0, 0.5)
    scene.player.move(above, true)
    await process_frame
    var events_before := scene.roots_events
    var plan_times: Array[int] = []
    var plan_delta := Vector3i.ZERO
    var previous: Vector3i
    var t0: int
    for i in ROUNDS + 1:
        scene.player.move(above + Vector3(128.0, 0.0, 0.0), true)
        previous = world.counters()
        t0 = Time.get_ticks_usec()
        scene.player.move(above, true)
        var elapsed := Time.get_ticks_usec() - t0
        var delta := world.counters() - previous
        if i == 0:
            plan_delta = delta
        else:
            plan_times.append(elapsed)
            _check(delta == plan_delta, name + " plano tem custo estrutural determinístico")
    _check(layer.views.is_empty() and layer.local_name().is_empty() and plan_delta.y == 0 and plan_delta.z == 0,
        name + " invisível no alto sem ler voxels nem consultar chunks")
    var times: Array[int] = []
    var resolved := Vector3i.ZERO
    for i in ROUNDS + 1:
        var before := world.counters()
        var start := Time.get_ticks_usec()
        scene.player.move(entry)
        var elapsed := Time.get_ticks_usec() - start
        var delta := world.counters() - before
        if i == 0:
            resolved = delta
        else:
            times.append(elapsed)
            _check(delta == resolved, name + " custo estrutural determinístico")
        if i < ROUNDS:
            scene.player.move(above)
            await process_frame
    var meshes := _snapshot(layer)
    if meshes.is_empty():
        _check(false, "%s: nenhuma malha na seed %d, centro %s, plano %s" % [name, SEED, center, layer.plan])
        return {}
    _check(layer.local_name() == name, name + " nome correto sem carregar arquivo externo")
    var expected_roots_events := Vector2i.ZERO if is_rust else Vector2i(ROUNDS + 1, ROUNDS)
    _check(scene.roots_events - events_before == expected_roots_events,
        name + " não altera eventos de descoberta do duelo")
    var initial := _resources(layer)
    var materials := {}
    var sites := 0
    var tris := 0
    for key: Vector2i in layer.views:
        var node: MeshInstance3D = layer.views[key]
        var mesh: ArrayMesh = node.mesh
        var surface := mesh.get_surface_count()
        var markers: Array = layer.sites_by_chunk[key]
        sites += markers.size()
        _check(surface == 1 and node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
            name + " superfície única sem sombras")
        if surface == 0:
            continue
        var n := _tris(mesh)
        tris += n
        var material := mesh.surface_get_material(0) as StandardMaterial3D
        _check(n > 0 and n <= markers.size() * MAX_TRIS_PER_SITE and material != null
            and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
            name + " orçamento e material opaco em " + str(key))
        if material != null:
            materials[material.get_instance_id()] = true
    _check(sites > 0 and sites <= MAX_SITES and meshes.size() <= sites and materials.size() == 1
        and layer.get_child_count() == meshes.size(), name + " uma malha por chunk, um material compartilhado")
    var max_reads := 9 * MAX_SITES if is_rust else 31 * MAX_SITES
    _check(resolved.x == 0 and resolved.y > 0 and resolved.y <= max_reads and resolved.z <= MAX_SITES,
        name + " entrada no interior reutiliza plano e limita sondas aos chunks candidatos")

    previous = world.counters()
    for i in 60:
        await process_frame
    var idle := world.counters() - previous
    for i in 80:
        scene.player.move(entry + Vector3(float(i & 1), 0.0, 0.0))
    var move := world.counters() - previous - idle
    _check(idle == Vector3i.ZERO and move == Vector3i.ZERO and initial == _resources(layer),
        name + " parado e movimento local não consultam nem reconstroem")

    var key: Vector2i = meshes.keys()[0]
    var irrelevant := key + Vector2i(50, 50)
    previous = world.counters()
    world.stream(irrelevant, true)
    world.stream(irrelevant, false)
    world.block_changed.emit(Vector3i(irrelevant.x << 4, center.y, irrelevant.y << 4), 0, 1)
    var unrelated := world.counters() - previous
    _check(unrelated == Vector3i.ZERO and initial == _resources(layer),
        name + " chunk e edição fora do plano não consultam")
    world.stream(key, false)
    await process_frame
    var expected := initial.duplicate()
    expected.erase(key)
    _check(expected == _resources(layer) and layer.get_child_count() == expected.size(),
        name + " desativação retira só a malha do chunk certo")
    previous = world.counters()
    t0 = Time.get_ticks_usec()
    world.stream(key, true)
    var reload_us := Time.get_ticks_usec() - t0
    var reloaded := world.counters() - previous
    _check(_snapshot(layer) == meshes and _same_other_chunks(initial, _resources(layer), key)
        and _resources(layer).get(key) != initial[key], name + " recarga refaz só a malha apropriada")
    var edit_delta := Vector3i.ZERO
    if is_rust:
        var markers: Array = layer.sites_by_chunk[key]
        var support: Vector3i = markers[0].support_cell
        var blocks: PackedByteArray = world.voxels[Vector2i(support.x >> 4, support.z >> 4)]
        var prior := int(blocks[(support.x & 15) + ((support.z & 15) << 4) + (support.y << 8)])
        previous = world.counters()
        var reference := _resources(layer)
        world.edit(support, 0)
        edit_delta = world.counters() - previous
        _check(_snapshot(layer).get(key) != meshes[key]
            and _same_other_chunks(reference, _resources(layer), key),
            name + " retirada da rocha muda só a malha afetada")
        world.edit(support, prior)

    print("GALLERY_EVENT name=", name, " seed=", SEED, " center=", center, " samples=", ROUNDS,
        " plan_p50_p95_us=", _percentiles(plan_times), " plan_columns=", plan_delta.x,
        " enter_p50_p95_us=", _percentiles(times),
        " enter_columns_voxels_queries=", resolved, " sites=", sites, " meshes=", meshes.size(),
        " opaque_materials=", materials.size(), " tris=", tris, " geometry_hash=", hash(meshes),
        " idle=", idle, " local_move=", move, " unrelated=", unrelated, " reload_us=", reload_us,
        " reload_columns_voxels_queries=", reloaded, " edit_columns_voxels_queries=", edit_delta)
    return meshes


func _snapshot(layer: Node3D) -> Dictionary:
    var data := {}
    for key: Vector2i in layer.views:
        var mesh: ArrayMesh = layer.views[key].mesh
        if mesh.get_surface_count() != 1:
            data[key] = [mesh.get_surface_count()]
            continue
        var arrays := mesh.surface_get_arrays(0)
        data[key] = [_tris(mesh), hash(arrays[Mesh.ARRAY_VERTEX]), hash(arrays[Mesh.ARRAY_NORMAL]),
            hash(arrays[Mesh.ARRAY_COLOR]), hash(arrays[Mesh.ARRAY_INDEX])]
    return data


func _resources(layer: Node3D) -> Dictionary:
    var data := {}
    for key: Vector2i in layer.views:
        var node: MeshInstance3D = layer.views[key]
        data[key] = [node.get_instance_id(), node.mesh.get_instance_id()]
    return data


func _same_other_chunks(a: Dictionary, b: Dictionary, key: Vector2i) -> bool:
    a = a.duplicate()
    b = b.duplicate()
    a.erase(key)
    b.erase(key)
    return a == b


func _tris(mesh: ArrayMesh) -> int:
    var indices := mesh.surface_get_array_index_len(0)
    return (indices if indices > 0 else mesh.surface_get_array_len(0)) / 3


func _percentiles(samples: Array[int]) -> Array[int]:
    samples.sort()
    return [samples[ceili(samples.size() * 0.5) - 1], samples[ceili(samples.size() * 0.95) - 1]]


func _check(ok: bool, label: String) -> void:
    if not ok:
        _failures += 1
        push_error(label)
