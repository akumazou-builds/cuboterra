extends "res://tools/bench_ferrum.gd"
## Godot 4.7.2 --headless -s tools/bench_ferrum_cue.gd [-- --baseline]
## Uma sequência física pausada e sinais repetidos no controlador real.
## CPU local/eventos e topologia, não tempo de desenho, FPS ou GPU.
const FERRUM_IDS = preload("res://scripts/core/ids.gd")
const REPEATED := 224
const ROTATIONS := 36
const SUSPEND_CYCLES := 12

var _baseline := false
var _effects := 0


func _run() -> void:
    _baseline = "--baseline" in OS.get_cmdline_user_args()
    root.get_node("Sfx").stop_playback()
    _boss_script = load(ACTOR_PATH)
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD
    if _world_script.reload() != OK:
        quit(1)
        return
    var game := _iron_fixture({})
    if is_instance_valid(game.ferrum_encounter):
        node_added.connect(_trace_pattern)
        await _cue_scenario(game)
        node_added.disconnect(_trace_pattern)
    game.queue_free()
    await process_frame
    await create_timer(0.12).timeout
    _check(_effects == 0 and _light_nodes_created == 0, "Sem Timer-nó, partículas, luz 3D ou colisores nos avisos")
    print("FERRUM_CUE_RESULT effects=", _effects, " lights=", _light_nodes_created, " failures=", _failures)
    quit(int(_failures != 0))


func _trace_pattern(node: Node) -> void:
    _trace_light(node)
    if node is Timer or node is CPUParticles3D or node is GPUParticles3D or node is CollisionObject3D:
        _effects += 1


func _cue_scenario(game: FerrumFixture) -> void:
    var world := game.world
    var system := game.ferrum_encounter
    var above := RUST_FEET + Vector3.UP * 64.0
    game.player.move(above, true)
    await process_frame
    var lights := _ferrum_light_points()
    var integer_before := _lighting(world, lights)
    var blocks := _terrain_hashes(world)
    var signals := _signal_counts(game)
    var none := _cue_tweens()
    var outside := await _cue_idle(world)
    _check(outside == Vector3i.ZERO and system.get_child_count() == 0 and _cue_tweens() == none,
        "Fora do salão: sem apresentação, tween ou leituras novas")
    game.player.move(RUST_FEET, true)
    await process_frame
    var idle := await _cue_idle(world)
    _check(idle == Vector3i.ZERO and not is_instance_valid(system.warning)
        and not is_instance_valid(system.boss) and _cue_tweens() == none,
        "Altar em repouso sem aviso, ator, tween ou consulta")
    if not _activate_ferrum(game):
        _check(false, "Mira real não invocou Ferrúm")
        return
    var actor: Node3D = system.boss
    var certified := _certified_safe_cells(world, system.arena)
    if certified.is_empty():
        _check(false, "Nenhuma célula certificada fora das placas")
        return
    var inside := certified[0]
    game.player.move(inside)
    var actual := await _physical_pattern(game, actor, none)
    if actual.is_empty():
        return
    actor.set_physics_process(false)
    var order: PackedVector3Array = actual.order
    var radius: float = actual.radius
    var meshes_before := _mesh_ids(actor)
    var locations: Dictionary = world.contacts.locations.duplicate()
    var observed := {"nodes": {}, "meshes": {}, "materials": {}, "shaders": {}, "vertices": 0, "triangles": 0}
    var before: Vector3i = world.counters()
    var starts: Array[int] = []
    var hits: Array[int] = []
    var stops: Array[int] = []
    var problems := 0
    for i in REPEATED:
        # Fixture only: deliver the contract's signals in their legal phase,
        # without asking the boss to run new attacks on this synthetic path.
        actor.phase = &"windup"
        var t := Time.get_ticks_usec()
        actor.telegraph.emit(order, radius, 1.10, 0.56)
        starts.append(Time.get_ticks_usec() - t)
        var plate := system.warning as MeshInstance3D
        if not (_cue_matches(plate, order, radius, observed) and _plate_indices(plate, -1, 0)
                and _cue_tweens() == none and not plate.is_processing() and not plate.is_physics_processing()):
            problems += 1
        var until := i % 4
        actor.phase = &"pulse"
        for j in until:
            t = Time.get_ticks_usec()
            actor.impact_at.emit(j, order[j], radius)
            hits.append(Time.get_ticks_usec() - t)
            if not _plate_indices(plate, j, j + 1 if j < 2 else -1):
                problems += 1
            if _cue_tweens().size() != none.size() + (0 if _baseline else 1):
                problems += 1
        t = Time.get_ticks_usec()
        actor.cleared.emit()
        stops.append(Time.get_ticks_usec() - t)
        if _overlay_visible(system) or _cue_tweens() != none:
            problems += 1
        if i % 16 == 15:
            await process_frame
    var stress_delta: Vector3i = world.counters() - before
    _check(problems == 0 and observed.nodes.size() == 1 and observed.meshes.size() == 1
        and observed.materials.size() == 1 and observed.shaders.size() == 1,
        "224 liga/desliga: uma malha, nó, material e shader; Tween exclusivo do pulso e sem resíduos")
    _check(stress_delta == Vector3i.ZERO and world.contacts.locations == locations
        and _mesh_ids(actor) == meshes_before, "224 sequências sintéticas de cue zero scans ou novos contatos")
    var rotated := _rotate_stress(game, actor, order, radius, none)
    await _sparse_signal(actor, system, order, radius, none)
    var cancelled := await _cue_cancel_stress(game, actor, order, radius, inside, none)
    await _cue_dispose(game, actor, order, radius, signals, above, none)
    var same_light := integer_before == _lighting(world, lights)
    _check(same_light and lights.size() == 42 and blocks == _terrain_hashes(world)
        and world.desired_writes == 0 and world.lighting_writes == 0 and _light_nodes_created == 0,
        "42 amostras reais de luz/spawn, terreno e alturas intactos")
    print("FERRUM_CUE_METRICS baseline=", _baseline, " driver_patterns=", REPEATED, " stress_reads=", stress_delta,
        " budget={nodes:", observed.nodes.size(), " meshes:", observed.meshes.size(), " surfaces:1",
        " vertices:", observed.vertices, " triangles:", observed.triangles, " mats:", observed.materials.size(), "}",
        " telegraph_p50_p95_us=", _percentiles(starts), " impact_p50_p95_us=", _percentiles(hits),
        " clear_p50_p95_us=", _percentiles(stops), " rotations=", rotated, " suspensions=", cancelled,
        " actual=", actual, " idle=", idle, " outside=", outside, " integer_light_spawn=", lights.size())


func _physical_pattern(game: FerrumFixture, actor: Node3D, none: Dictionary) -> Dictionary:
    var system := game.ferrum_encounter
    var watch := {"order": PackedVector3Array(), "hits": [], "radius": 0.0, "t": 0.0, "spacing": 0.0,
        "start_frame": 0, "impact_frames": [], "exact": true, "shapes": {}}
    actor.telegraph.connect(func(points: PackedVector3Array, radius: float, t: float, spacing: float) -> void:
        if watch.order.is_empty():
            watch.order = points.duplicate()
            watch.radius = radius
            watch.t = t
            watch.spacing = spacing
            watch.start_frame = _physics_frame_number()
            var temp := {"nodes": {}, "meshes": {}, "materials": {}, "shaders": {}, "vertices": 0, "triangles": 0}
            watch.exact = _cue_matches(system.warning as MeshInstance3D, points, radius, temp)
    )
    actor.impact_at.connect(func(index: int, point: Vector3, radius: float) -> void:
        if watch.order.size() == 3 and watch.hits.size() < 3:
            watch.exact = watch.exact and index == watch.hits.size() and index >= 0 and index < 3
            if index >= 0 and index < 3:
                watch.exact = watch.exact and point.is_equal_approx(watch.order[index]) and is_equal_approx(radius, watch.radius)
                var next := index + 1 if index < 2 else -1
                watch.exact = watch.exact and _plate_indices(system.warning as MeshInstance3D, index, next)
                watch.hits.append(index)
                watch.impact_frames.append(_physics_frame_number())
    )
    for _i in 450:
        if watch.hits.size() >= 1:
            break
        await physics_frame
    if watch.hits != [0]:
        _check(false, "A sequência real não chegou isoladamente ao pulso 0")
        return {}
    var cue := system.warning as MeshInstance3D
    if cue == null:
        _check(false, "Pulso real não criou cue")
        return {}
    var at_pause := _physics_frame_number()
    var first := _fade(cue)
    var animation := _cue_tweens()
    paused = true
    await create_timer(0.30, true).timeout
    var frozen := _fade(cue)
    var held: bool = watch.hits == [0] and actor.pulse_index == 0
    paused = false
    await create_timer(0.065).timeout
    var later := _fade(cue)
    _check(held and first == frozen and (_baseline or (later < frozen and animation.size() == none.size() + 1)),
        "Pausa efetiva congela o pulso e seu fade, retomar continua sem recuperar ordem adiantada")
    var exposed := false
    for _i in 320:
        if watch.hits.size() == 3 and actor.phase == &"exposed":
            exposed = true
            break
        await physics_frame
    _check(exposed and watch.hits == [0, 1, 2] and watch.exact and not _overlay_visible(system)
        and _cue_tweens() == none and world_contact(game) == 1,
        "Sequência física 0→1→2, posições/raios prontos, três relatos e limpeza na exposição")
    if not exposed:
        return {}
    var f: Array = watch.impact_frames
    return {"order": watch.order, "radius": watch.radius, "seconds_to_first": watch.t, "spacing": watch.spacing,
        "pulse_indices": watch.hits, "first_impact_tick": f[0] - watch.start_frame,
        "pause_tick": at_pause, "observed_tick_diffs_including_pause": [f[1] - f[0], f[2] - f[1]]}


func _physics_frame_number() -> int:
    return Engine.get_physics_frames()


func world_contact(game: FerrumFixture) -> int:
    return game.world.contacts.locations.size()


func _cue_tweens() -> Dictionary:
    var out := {}
    for tween: Tween in get_processed_tweens():
        if tween != null and tween.is_valid():
            out[tween.get_instance_id()] = true
    return out


func _cue_idle(world: Node) -> Vector3i:
    var before: Vector3i = world.counters()
    await create_timer(0.12).timeout
    return world.counters() - before


func _fade(plate: MeshInstance3D) -> float:
    if _baseline:
        return 0.0
    return float(plate.material_override.get_shader_parameter("impact_fade"))


func _plate_indices(plate: MeshInstance3D, actual: int, next: int) -> bool:
    if plate == null or not _is_shader(plate):
        return false
    var mat := plate.material_override as ShaderMaterial
    var impact_value: Variant = mat.get_shader_parameter("impact_index")
    var impact_matches := actual == -1 if impact_value == null else int(impact_value) == actual
    return impact_matches and (_baseline or int(mat.get_shader_parameter("next_index")) == next)


func _is_shader(plate: MeshInstance3D) -> bool:
    return plate.material_override is ShaderMaterial


func _cue_matches(plate: MeshInstance3D, order: PackedVector3Array, radius: float, controls: Dictionary) -> bool:
    if (plate == null or not plate.is_visible_in_tree() or not _is_shader(plate) or plate.get_child_count() != 0
            or not plate.mesh is ArrayMesh or plate.mesh.get_surface_count() != 1):
        return false
    controls.nodes[plate.get_instance_id()] = true
    controls.materials[plate.material_override.get_instance_id()] = true
    controls.shaders[plate.material_override.shader.get_instance_id()] = true
    var mesh_id := plate.mesh.get_instance_id()
    if not controls.meshes.has(mesh_id):
        var mesh := plate.mesh as ArrayMesh
        controls.meshes[mesh_id] = true
        controls.vertices = mesh.surface_get_array_len(0)
        controls.triangles = _tris(mesh)
        return _warning_discs_match(plate, order, radius)
    return true


func _rotate_stress(game: FerrumFixture, actor: Node3D, order: PackedVector3Array, radius: float,
        none: Dictionary) -> Dictionary:
    var system := game.ferrum_encounter
    var before: Vector3i = game.world.counters()
    var keys := {"nodes": {}, "meshes": {}, "materials": {}, "shaders": {}, "vertices": 0, "triangles": 0}
    var samples: Array[int] = []
    for i in ROTATIONS:
        var shift := i % 3
        var cycled := PackedVector3Array([order[shift], order[(shift + 1) % 3], order[(shift + 2) % 3]])
        actor.phase = &"windup"
        var t := Time.get_ticks_usec()
        actor.telegraph.emit(cycled, radius, 1.10, 0.56)
        samples.append(Time.get_ticks_usec() - t)
        _check(_cue_matches(system.warning as MeshInstance3D, cycled, radius, keys)
            and _cue_tweens() == none, "Rotação mantém os mesmos discos anunciados sem Tween na espera")
        actor.cleared.emit()
    var delta: Vector3i = game.world.counters() - before
    _check(keys.nodes.size() == 1 and keys.materials.size() == 1 and delta == Vector3i.ZERO,
        "Troca cíclica preserva o nó/material e não consulta o mundo")
    return {"patterns": ROTATIONS, "nodes": keys.nodes.size(), "meshes": keys.meshes.size(),
        "mats": keys.materials.size(), "event_p50_p95_us": _percentiles(samples), "reads": delta}


func _cue_cancel_stress(game: FerrumFixture, actor: Node3D, order: PackedVector3Array, radius: float,
        point: Vector3, none: Dictionary) -> Vector3i:
    var system := game.ferrum_encounter
    var bounds: AABB = system.duel_bounds
    var beside := Vector3(bounds.end.x + 0.15, point.y, point.z)
    var before: Vector3i = game.world.counters()
    var instances := {}
    for i in SUSPEND_CYCLES:
        actor.phase = &"windup"
        actor.telegraph.emit(order, radius, 1.10, 0.56)
        var cue := system.warning as MeshInstance3D
        instances[cue.get_instance_id()] = true
        actor.phase = &"pulse"
        actor.impact_at.emit(0, order[0], radius)
        var running := _cue_tweens()
        actor.impact_at.emit(0, order[0] + Vector3.RIGHT * 0.25, radius)
        _check(_plate_indices(cue, 0, 1) and _cue_tweens() == running,
            "Centro inválido não altera ordem nem relógio do impacto anterior")
        game.player.move(beside)
        _check(system.boss == actor and not actor.is_physics_processing()
            and not _overlay_visible(system) and _cue_tweens() == none and world_contact(game) == 0,
            "Suspender o encontro retira cue/Tween/contato de imediato")
        actor.phase = &"pulse"
        actor.impact_at.emit(1, order[1], radius)
        actor.phase = &"windup"
        actor.telegraph.emit(order, radius, 1.10, 0.56)
        _check(not _overlay_visible(system) and _cue_tweens() == none, "Sinais atrasados em suspensão não recriam aviso")
        game.player.move(point)
        _check(system.boss == actor and actor.is_physics_processing() and world_contact(game) == 1,
            "Retomar reusa o ator e o único contato")
        actor.set_physics_process(false)
        await process_frame
    var delta: Vector3i = game.world.counters() - before
    _check(delta == Vector3i.ZERO and instances.size() == 1, "12 suspensões e reentradas sem polls ou nós adicionais")
    return delta


func _cue_dispose(game: FerrumFixture, actor: Node3D, order: PackedVector3Array, radius: float,
        signals: Array[int], above: Vector3, none: Dictionary) -> void:
    var system := game.ferrum_encounter
    var world := game.world
    actor.phase = &"windup"
    actor.telegraph.emit(order, radius, 1.10, 0.56)
    actor.phase = &"pulse"
    actor.impact_at.emit(0, order[0], radius)
    var old_cue: Node3D = system.warning
    var at := Vector3i(Vector3(system.arena.approach).floor()) - Vector3i.UP
    var key := Vector2i(at.x >> 4, at.z >> 4)
    var chunk = world.chunks[key]
    var index := (at.x & 15) + ((at.z & 15) << 4) + (at.y << 8)
    var old: int = chunk.blocks[index]
    var before: Vector3i = world.counters()
    chunk.blocks[index] = FERRUM_IDS.AIR
    world.block_changed.emit(at, old, FERRUM_IDS.AIR)
    var delta: Vector3i = world.counters() - before
    _check(old != 0 and delta.x == 0 and delta.y > 0 and delta.y < 6000
        and not _overlay_visible(system) and _cue_tweens() == none and world_contact(game) == 0,
        "Invalidação do apoio cancela aviso/Tween/contato enquanto está ativo")
    await process_frame
    _check(not is_instance_valid(old_cue) and not is_instance_valid(actor),
        "Invalidação desaloca ator e cue, não só esconde")
    chunk.blocks[index] = old
    world.block_changed.emit(at, FERRUM_IDS.AIR, old)
    game.player.move(above, true)
    await process_frame
    game.player.move(RUST_FEET, true)
    await process_frame
    if not _activate_ferrum(game):
        _check(false, "Restaurar apoio e reentrar deve recriar oportunidade real")
        return
    var final: Node3D = system.boss
    final.set_physics_process(false)
    final.phase = &"windup"
    final.telegraph.emit(order, radius, 1.10, 0.56)
    final.phase = &"pulse"
    final.impact_at.emit(0, order[0], radius)
    var last_cue: Node3D = system.warning
    game.player.move(above, true)
    _check(not _overlay_visible(system) and _cue_tweens() == none and world_contact(game) == 0,
        "Sair do salão cancela o impacto mesmo antes de completar a animação")
    await process_frame
    _check(not is_instance_valid(last_cue) and not is_instance_valid(final)
        and system.get_child_count() == 0 and _signal_counts(game) == signals and _cue_tweens() == none,
        "Saída sem ator, nó, Tween ou novos callbacks")
    print("FERRUM_CUE_DISPOSALS support=", at, " columns_voxels_readiness=", delta, " immediately_freed=2")


func _sparse_signal(actor: Node3D, system: Node3D, order: PackedVector3Array,
        radius: float, none: Dictionary) -> void:
    if _baseline:
        return
    actor.phase = &"windup"
    actor.telegraph.emit(order, radius, 1.10, 0.56)
    var cue := system.warning as MeshInstance3D
    actor.impact_at.emit(0, order[0], radius)
    _check(_plate_indices(cue, -1, 0) and _cue_tweens() == none, "Evento de pulso em fase incorreta é ignorado")
    actor.phase = &"pulse"
    actor.impact_at.emit(0, order[0], radius)
    await create_timer(0.048).timeout
    var active := _cue_tweens()
    var fading := _fade(cue)
    actor.impact_at.emit(0, order[0], radius)
    _check(_cue_tweens() == active and _fade(cue) == fading, "Impacto duplicado não reinicia o destaque")
    actor.impact_at.emit(2, order[2], radius)
    var spent: int = cue.material_override.get_shader_parameter("spent_mask")
    _check(_plate_indices(cue, 2, -1) and spent == 5, "Placa sem sinal real não conta como gasta em 0→2")
    actor.impact_at.emit(1, order[1], radius)
    _check(_plate_indices(cue, 2, -1) and cue.material_override.get_shader_parameter("spent_mask") == 5,
        "Sinal antigo não regressa a ordem nem confirma a placa pulada")
    await create_timer(0.24).timeout
    _check(_fade(cue) <= 0.001 and _cue_tweens() == none and _plate_indices(cue, 2, -1),
        "Destaque acaba sozinho sem agendar o resto do efeito")
    actor.cleared.emit()
