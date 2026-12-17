extends "res://tools/bench_vitral.gd"
## Godot 4.7.2 --headless -s tools/bench_dona_brota_cue.gd [-- --before-cue]
## Física de tempo real e sinais no controlador, sem I/O de saves ou medição de FPS.
const BROTA_CONTROLLER := "res://scripts/systems/dona_brota_encounter.gd"
const CYCLES := 224
const SUSPENSIONS := 12

var _before_cue := false
var _effects := 0


class BrotaCueFixture extends VitralFixture:
    var dona_brota_encounter: Node3D


func _run() -> void:
    _before_cue = "--before-cue" in OS.get_cmdline_user_args()
    root.get_node("Sfx").stop_playback()
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD
    if _world_script.reload() != OK:
        quit(1)
        return
    var game := _brota_fixture()
    if is_instance_valid(game.dona_brota_encounter):
        node_added.connect(_trace_effect)
        await _exercise_cues(game)
        node_added.disconnect(_trace_effect)
    game.queue_free()
    await process_frame
    _check(_effects == 0 and _light_nodes_created == 0, "Sem colisores, partículas, nós Timer ou Light3D")
    print("BROTA_CUE_SUMMARY failures=", _failures, " lights=", _light_nodes_created, " effects=", _effects)
    quit(int(_failures != 0))


func _brota_fixture() -> BrotaCueFixture:
    var game := BrotaCueFixture.new()
    root.add_child(game)
    game.meta = {"cave_layout": 2}
    game.world = _world_script.new()
    game.player.stats = game.stats
    for node: Node in [game.world, game.player, game.stats, game.mobs]:
        game.add_child(node)
    var world := game.world
    world.set_process(false)
    world.generator = TerrainCounter.new(SEED, 1.0, false, 2)
    world.seed_value = SEED
    world.cave_layout = 2
    world.light_level = 0.75
    world._solid_tbl = preload("res://scripts/voxel/block_database.gd").SOLID
    var center := Network.center(ROOTS.x, ROOTS.y, SEED)
    for x in range((center.x - 22) >> 4, ((center.x + 22) >> 4) + 1):
        for z in range((center.z - 22) >> 4, ((center.z + 22) >> 4) + 1):
            var chunk := Chunk.new(x, z)
            world.generator.generate_chunk(chunk)
            chunk.compute_heights()
            chunk.scan_torches()
            chunk.state = 1
            chunk.simulating = true
            world.chunks[Vector2i(x, z)] = chunk
    game.root_grotto = Controller.new()
    game.add_child(game.root_grotto)
    game.root_grotto.setup(game)
    var script: Script = load(BROTA_CONTROLLER)
    if script == null or not script.can_instantiate():
        _check(false, "Controlador de Dona Brota não compilou")
        return game
    game.dona_brota_encounter = script.new()
    game.add_child(game.dona_brota_encounter)
    game.dona_brota_encounter.setup(game)
    return game


func _exercise_cues(game: BrotaCueFixture) -> void:
    var system := game.dona_brota_encounter
    var world := game.world
    var listeners := _signal_counts(game)
    var outside := ROOTS_FEET + Vector3.UP * 64.0
    var no_tweens := _active_tweens()
    var terrain := _terrain_hashes(world)
    game.player.move(outside, true)
    await process_frame
    var distant := await _wait_idle(world)
    _check(distant == Vector3i.ZERO and system.get_child_count() == 0, "Fora das Raízes não há cena nem sondas")
    game.player.move(ROOTS_FEET, true)
    await process_frame
    var points := _light_points(world, game.root_grotto.plan, Vector3i(ROOTS_FEET.floor()))
    var lights := _lighting(world, points)
    var idle := await _wait_idle(world)
    _check(idle == Vector3i.ZERO and _active_tweens() == no_tweens and system.get_child_count() == 1
        and not is_instance_valid(system.warning) and not is_instance_valid(system.eruption)
        and not is_instance_valid(system.boss), "Repouso: só o altar, nada de nós de ataque ou leituras")
    if not _activate_brota(game):
        _check(false, "Mira e uso reais não invocaram Dona Brota")
        return
    var actor: Node3D = system.boss
    var feet := _target_floor(world, system.arena.bounds, actor.global_position)
    game.player.move(feet)
    var live := await _cycle_with_pauses(game, actor, no_tweens)
    if live.is_empty():
        return
    actor.set_physics_process(false)
    var stats := await _drive_cycles(game, actor, live.point, live.radius, live.seconds, no_tweens)
    if stats.is_empty():
        return
    var suspended := await _suspend_local(game, actor, feet, live.point, live.radius, live.seconds, no_tweens)
    await _dispose_cues(game, actor, live.point, live.radius, live.seconds, outside, listeners, no_tweens, stats.ids)
    _check(points.size() == 42 and lights == _lighting(world, points) and terrain == _terrain_hashes(world)
        and world.desired_writes == 0 and world.lighting_writes == 0 and game.saves == 0,
        "42 pontos da luz inteira e spawn, terreno e progresso são idênticos após o duelo descartável")
    print("BROTA_CUE_HASHES terrain=", _hash(terrain), " light_spawn=", _hash(lights))
    print("BROTA_CUE_FINAL before=", _before_cue, " live=", live, " events=", stats, " idle=", idle,
        " outside=", distant, " suspended=", suspended, " light_spawn=", points.size(), " failures=", _failures)


func _cycle_with_pauses(game: BrotaCueFixture, actor: Node3D, no_tweens: Dictionary) -> Dictionary:
    var system := game.dona_brota_encounter
    var world := game.world
    var seen := {"warn": [], "burst": [], "clears": 0, "bad": 0, "first": 0, "eruption_tick": 0, "stopped": 0,
        "warn_tween": null}
    var watch := func(point: Vector3, radius: float, seconds: float) -> void:
        seen.warn = [point, radius, seconds]
        seen.first = Engine.get_physics_frames()
        if not _check_cue_geometry(system.warning, point, radius, false):
            seen.bad += 1
        if not _before_cue:
            var tween: Tween = system.warning.get("_animation")
            if tween != null:
                seen.warn_tween = weakref(tween)
    var burst := func(point: Vector3, radius: float) -> void:
        seen.burst = [point, radius]
        seen.eruption_tick = Engine.get_physics_frames()
        if not _check_cue_geometry(system.eruption, point, radius, true) or _shown(system.warning):
            seen.bad += 1
        var rest := _active_tweens()
        var old: Tween = null if seen.warn_tween == null else seen.warn_tween.get_ref()
        if old != null and old.is_valid() and not old.is_running():
            seen.stopped += 1
            rest.erase(old.get_instance_id())
        if (not _before_cue and system.warning.get("_animation") != null) or rest.size() != no_tweens.size() + 1:
            seen.bad += 1
    var clear_seen := func() -> void:
        seen.clears += 1
        if _shown(system.warning):
            seen.bad += 1
    actor.telegraph.connect(watch)
    actor.eruption_at.connect(burst)
    actor.telegraph_cleared.connect(clear_seen)
    for _i in 300:
        if not seen.warn.is_empty():
            break
        await physics_frame
    if seen.warn.is_empty() or not _shown(system.warning):
        _check(false, "Aviso não surgiu no ciclo físico")
        return {}
    var point: Vector3 = seen.warn[0]
    var radius: float = seen.warn[1]
    var shifted := point + Vector3(0.22, 0.001, 0.0)
    _check(system.arena.bounds.has_point(shifted) and shifted.distance_to(point) > 0.20,
        "Alvo foi deslocado dentro da área de dano depois do travamento")
    game.player.move(shifted)
    var delta0: Vector3i = world.counters()
    await create_timer(0.14).timeout
    var w := system.warning as MeshInstance3D
    var p := _warning_progress(w)
    var warp := w.global_transform
    var windup_clock: float = actor._phase_time
    var wa := _active_tweens()
    var frame := Engine.get_physics_frames()
    paused = true
    await create_timer(0.27, true).timeout
    var stopped_ticks := Engine.get_physics_frames() - frame
    _check(actor.phase == &"windup" and actor._phase_time == windup_clock and _warning_progress(w) == p
        and _active_tweens() == wa and w.global_transform == warp and world.counters() == delta0,
        "Pausa pausa relógio/arte do aviso, não lê o mundo, centro continua travado")
    paused = false
    await create_timer(0.10).timeout
    _check(_before_cue or (p > 0.0 and _warning_progress(w) > p and wa.size() == no_tweens.size() + 1),
        "Após pausar, a arte do aviso retoma sem criar uma segunda animação")
    for _i in 245:
        if not seen.burst.is_empty():
            break
        await physics_frame
    if seen.burst.is_empty() or not _shown(system.eruption):
        _check(false, "Raízes físicas não surgiram")
        return {}
    var e := system.eruption as MeshInstance3D
    # Este ponto já é o primeiro physics_frame posterior ao sinal de impacto.
    var original: Tween = null if seen.warn_tween == null else seen.warn_tween.get_ref()
    _check(original == null or not original.is_valid(),
        "Tween da preparação parado no impacto não permanece válido no quadro seguinte")
    var root_animation: Tween = system.get("_eruption_tween")
    var old_root: WeakRef = weakref(root_animation) if root_animation != null else null
    root_animation = null
    await create_timer(0.08).timeout
    var r := e.global_transform
    var root_phase: StringName = actor.phase
    var root_clock: float = actor._phase_time
    var rs := _active_tweens()
    var root_reads: Vector3i = world.counters()
    paused = true
    await create_timer(0.24, true).timeout
    _check(actor.phase == root_phase and actor._phase_time == root_clock and e.global_transform == r
        and _active_tweens() == rs and _shown(e) and root_reads == world.counters(),
        "Pausa da raiz conserva a forma e o relógio sem qualquer consulta")
    paused = false
    await create_timer(0.075).timeout
    _check(e.global_transform != r or not _shown(e), "Animação de raiz retoma e termina")
    for _i in 120:
        if actor.phase == &"exposed" and not _shown(e):
            break
        await physics_frame
    actor.telegraph.disconnect(watch)
    actor.eruption_at.disconnect(burst)
    actor.telegraph_cleared.disconnect(clear_seen)
    var finished_root: Tween = old_root.get_ref() if old_root != null else null
    _check((finished_root == null or not finished_root.is_running())
        and (_before_cue or system.get("_eruption_tween") == null),
        "Fim das raízes desliga Tween e libera seu dono no candidato")
    var windup: int = seen.eruption_tick - seen.first - stopped_ticks
    var real_deltas: Vector3i = world.counters() - delta0
    _check(seen.burst == [point, radius] and radius == 1.35 and float(seen.warn[2]) == 1.10 and seen.bad == 0
        and seen.clears == 1 and game.player.hits == 1 and game.player.damage == 5.5
        and absf(float(windup) / Engine.physics_ticks_per_second - 1.10) <= 0.04
        and not _shown(w) and not _shown(e) and _active_tweens() == no_tweens,
        "Mesmo raio e ponto travado após o movimento, um impacto de 5,5 e animações finalizadas")
    return {"point": point, "radius": radius, "seconds": seen.warn[2], "windup_ticks": windup,
        "lock_sha256": _hash([seen.warn, seen.burst, game.player.hits, game.player.damage]), "voxels": real_deltas,
        "warning_tween_stopped_pending_flush": seen.stopped}


func _drive_cycles(game: BrotaCueFixture, actor: Node3D, point: Vector3, radius: float, seconds: float,
        no_tweens: Dictionary) -> Dictionary:
    var world := game.world
    var system := game.dona_brota_encounter
    var before: Vector3i = world.counters()
    var contacts: Dictionary = world.contacts.locations.duplicate()
    var warning_times: Array[int] = []
    var root_times: Array[int] = []
    var suspend_times: Array[int] = []
    var feet: Vector3 = game.player.global_position
    var beside := _near_outside(system.arena.bounds, feet)
    var nodes := [{}, {}]
    var ids := [{}, {}]
    var samples := {}
    var defects := 0
    for i in CYCLES:
        actor.phase = &"windup"
        var t := Time.get_ticks_usec()
        actor.telegraph.emit(point, radius, seconds)
        warning_times.append(Time.get_ticks_usec() - t)
        var w: MeshInstance3D = system.warning
        if not _sample_mesh(w, 0, nodes, ids, samples, point, radius):
            defects += 1
        if _active_tweens().size() != no_tweens.size() + (0 if _before_cue else 1):
            defects += 1
        actor.telegraph_cleared.emit()
        if _shown(w) or _active_tweens() != no_tweens:
            defects += 1
        actor.phase = &"eruption"
        t = Time.get_ticks_usec()
        actor.eruption_at.emit(point, radius)
        root_times.append(Time.get_ticks_usec() - t)
        var e: MeshInstance3D = system.eruption
        if not _sample_mesh(e, 1, nodes, ids, samples, point, radius) or _shown(w):
            defects += 1
        if _active_tweens().size() != no_tweens.size() + 1:
            defects += 1
        t = Time.get_ticks_usec()
        # Evento público real: passe para fora da arena, mas ainda dentro da gruta.
        # Cronometra o despacho junto com a suspensão; a reentrada não entra na amostra.
        game.player.move(beside)
        suspend_times.append(Time.get_ticks_usec() - t)
        if _shown(w) or _shown(e) or _active_tweens() != no_tweens or system.boss != actor:
            defects += 1
        game.player.move(feet)
        if world.contacts.locations != contacts:
            defects += 1
        actor.set_physics_process(false)
        if i % 16 == 15:
            await physics_frame
    var reads: Vector3i = world.counters() - before
    _check(defects == 0 and reads == Vector3i.ZERO and world.contacts.locations == contacts
        and nodes[0].size() == 1 and nodes[1].size() == 1 and nodes[0] != nodes[1]
        and ids[0].size() == 1 and ids[1].size() == 1 and ids[0] != ids[1],
        "224 pares: um nó/malha por fase, apenas efeitos visíveis têm Tween e zero sondas")
    if not samples.has(0) or not samples.has(1):
        return {}
    _check(int(samples[0].tris) == (48 if _before_cue else 24) and int(samples[1].tris) == 36,
        "Aviso e raízes mantêm o orçamento de topologia")
    print("BROTA_CUE_MESH_WARN ", samples[0])
    print("BROTA_CUE_MESH_ROOT ", samples[1])
    return {"cycles": CYCLES, "reads": reads, "warning_p50_p95_us": _percentiles(warning_times),
        "root_p50_p95_us": _percentiles(root_times), "suspend_event_p50_p95_us": _percentiles(suspend_times),
        "ids": [samples[0].id, samples[1].id]}


func _suspend_local(game: BrotaCueFixture, actor: Node3D, feet: Vector3, point: Vector3, radius: float,
        seconds: float, no_tweens: Dictionary) -> Vector3i:
    var system := game.dona_brota_encounter
    var world := game.world
    var b: AABB = system.arena.bounds
    var beside := _near_outside(b, feet)
    var before: Vector3i = world.counters()
    var errors := 0
    for i in SUSPENSIONS:
        actor.phase = &"windup"
        actor.telegraph.emit(point, radius, seconds)
        if i % 2 == 1:
            actor.telegraph_cleared.emit()
            actor.phase = &"eruption"
            actor.eruption_at.emit(point, radius)
        game.player.move(beside)
        if system.boss != actor or actor.is_physics_processing() or world.contacts.locations.size() != 0:
            errors += 1
        actor.phase = &"windup"
        actor.telegraph.emit(point, radius, seconds)
        actor.phase = &"eruption"
        actor.eruption_at.emit(point, radius)
        if _shown(system.warning) or _shown(system.eruption) or _active_tweens() != no_tweens:
            errors += 1
        game.player.move(feet)
        if system.boss != actor or not actor.is_physics_processing() or world.contacts.locations.size() != 1:
            errors += 1
        actor.set_physics_process(false)
        await process_frame
    var reads: Vector3i = world.counters() - before
    _check(errors == 0 and reads == Vector3i.ZERO, "12 suspensões alternam as fases; zero trabalho suspenso")
    return reads


func _dispose_cues(game: BrotaCueFixture, actor: Node3D, point: Vector3, radius: float, seconds: float,
        outside: Vector3, listeners: Array[int], no_tweens: Dictionary, ids: Array) -> void:
    var system := game.dona_brota_encounter
    actor.phase = &"windup"
    actor.telegraph.emit(point, radius, seconds)
    var w: Node3D = system.warning
    var e: Node3D = system.eruption
    game.player.move(outside, true)
    _check(not _shown(w) and not _shown(e) and _active_tweens() == no_tweens
        and game.world.contacts.locations.is_empty(), "Saída do salão cancela imediatamente as duas apresentações")
    await process_frame
    _check(not is_instance_valid(w) and not is_instance_valid(e) and not is_instance_valid(actor)
        and system.get_child_count() == 0 and _signal_counts(game) == listeners, "Saída libera os nós e mantém conexões")
    game.player.move(ROOTS_FEET, true)
    await process_frame
    if not _activate_brota(game):
        _check(false, "Reentrada não voltou a permitir o duelo")
        return
    var last: Node3D = system.boss
    last.set_physics_process(false)
    last.phase = &"windup"
    last.telegraph.emit(point, radius, seconds)
    w = system.warning
    last.telegraph_cleared.emit()
    last.phase = &"eruption"
    last.eruption_at.emit(point, radius)
    e = system.eruption
    _check(_shown(e) and not _shown(w) and _active_tweens().size() == no_tweens.size() + 1,
        "Uma nova tentativa reusa os recursos durante a fase corrente")
    if not _before_cue and is_instance_valid(w):
        _check(w.mesh.get_instance_id() == ids[0], "Aviso compartilha a malha também entre tentativas")
    game.stats.dead = true
    game.stats.died.emit()
    await process_frame
    _check(not is_instance_valid(w) and not is_instance_valid(e) and not is_instance_valid(last)
        and _active_tweens() == no_tweens and game.world.contacts.locations.is_empty()
        and _signal_counts(game) == listeners and await _wait_idle(game.world) == Vector3i.ZERO,
        "Morte durante a raiz desaloca as apresentações, sem resíduos ou sondas novas")


func _activate_brota(game: BrotaCueFixture) -> bool:
    var system := game.dona_brota_encounter
    if not is_instance_valid(system.marker):
        return false
    var focus: Vector3 = system.marker.global_position
    for offset: Vector3 in [Vector3.BACK, Vector3.FORWARD, Vector3.LEFT, Vector3.RIGHT]:
        var feet := focus + offset + Vector3.UP * 0.001
        if not system.arena.bounds.has_point(feet):
            continue
        game.player.move(feet)
        var origin := feet + Vector3.UP * 1.62
        var direction := origin.direction_to(focus + Vector3.UP * 0.15)
        var target: Dictionary = game.world.raycast(origin, direction, 3.0)
        if system.use_in_view(origin, direction, 3.0, target) and is_instance_valid(system.boss):
            return true
    return false


func _target_floor(world: Node, bounds: AABB, position: Vector3) -> Vector3:
    for d: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
        var p := position + d * 3.0
        var cell := Vector3i(p.floor())
        if (bounds.has_point(p) and world.get_block(cell.x, cell.y - 1, cell.z) != 0
                and world.get_block(cell.x, cell.y, cell.z) == 0 and world.get_block(cell.x, cell.y + 1, cell.z) == 0):
            return p
    return bounds.get_center()


func _check_cue_geometry(view: MeshInstance3D, point: Vector3, radius: float, eruption: bool) -> bool:
    if not _shown(view) or not view.mesh is ArrayMesh or view.mesh.get_surface_count() != 1:
        return false
    var wanted := point if eruption else point + Vector3.UP * 0.035
    if not view.global_position.is_equal_approx(wanted):
        return false
    var axes := view.global_basis
    if absf(axes.x.length() - radius) > 0.0005 or absf(axes.z.length() - radius) > 0.0005:
        return false
    var peak := 0.0
    var height := 0.0
    for p: Vector3 in view.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
        var vertex := axes * p
        peak = maxf(peak, Vector2(vertex.x, vertex.z).length())
        height = maxf(height, vertex.y)
    return peak <= radius + 0.002 and (height <= 0.85 if eruption else absf(peak - radius) <= 0.002)


func _sample_mesh(view: MeshInstance3D, kind: int, nodes: Array, ids: Array, samples: Dictionary,
        point: Vector3, radius: float) -> bool:
    if not _shown(view) or view.get_child_count() != 0 or view.is_processing() or view.is_physics_processing():
        return false
    var m := view.mesh as ArrayMesh
    if m == null:
        return false
    var id := m.get_instance_id()
    nodes[kind][view.get_instance_id()] = true
    if not ids[kind].has(id):
        ids[kind][id] = true
        var indices := m.surface_get_array_index_len(0)
        var verts := m.surface_get_array_len(0)
        samples[kind] = {"id": id, "surfaces": m.get_surface_count(), "verts": verts,
            "tris": int(float(indices if indices > 0 else verts) / 3.0), "data_sha256": _hash(m.surface_get_arrays(0))}
        return _check_cue_geometry(view, point, radius, kind == 1)
    return true


func _warning_progress(view: MeshInstance3D) -> float:
    if _before_cue:
        return 0.0
    var mat := view.material_override as ShaderMaterial
    return float(mat.get_shader_parameter("travel")) if mat != null else -1.0


func _shown(node: Node3D) -> bool:
    return is_instance_valid(node) and node.is_visible_in_tree()


func _active_tweens() -> Dictionary:
    var out := {}
    for tween: Tween in get_processed_tweens():
        if is_instance_valid(tween) and tween.is_valid() and tween.is_running():
            out[tween.get_instance_id()] = true
    return out


func _wait_idle(world: Node) -> Vector3i:
    var before: Vector3i = world.counters()
    await create_timer(0.12).timeout
    return world.counters() - before


func _hash(data: Variant) -> String:
    var digest := HashingContext.new()
    digest.start(HashingContext.HASH_SHA256)
    digest.update(var_to_bytes(data))
    return digest.finish().hex_encode()


func _trace_effect(node: Node) -> void:
    _trace_light(node)
    if node is Timer or node is CPUParticles3D or node is GPUParticles3D or node is CollisionObject3D:
        _effects += 1


func _near_outside(bounds: AABB, feet: Vector3) -> Vector3:
    var nearest := Vector3.INF
    var gap := 0.18
    for candidate: Vector3 in [Vector3(bounds.end.x + gap, feet.y, feet.z),
            Vector3(bounds.position.x - gap, feet.y, feet.z), Vector3(feet.x, feet.y, bounds.end.z + gap),
            Vector3(feet.x, feet.y, bounds.position.z - gap)]:
        if nearest == Vector3.INF or candidate.distance_squared_to(ROOTS_FEET) < nearest.distance_squared_to(ROOTS_FEET):
            nearest = candidate
    return nearest
