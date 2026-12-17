extends "res://tools/bench_barao.gd"
## Godot 4.7.2 --headless -s tools/bench_barao_cue.gd [-- --before-cue]
## Física de tempo real + eventos sintéticos no controlador, sem save ou FPS.
const CUE_CYCLES := 224
const CUE_SAMPLES := 16
const CUE_SUSPENDS := 12

const POOL_LO := Vector3i(821, 5, -50)
const POOL_HI := Vector3i(827, 9, -42)
var _before_cue := false
var _effects := 0


func _exercise_baron(game: BaronFixture) -> void:
    _before_cue = "--before-cue" in OS.get_cmdline_user_args()
    var system := game.barao_encounter
    var world := game.world
    var listeners := _signal_counts(game)
    node_added.connect(_count_effect)
    var outside := LAKE_SHORE + Vector3.UP * 64.0
    var none := _tween_ids()
    game.player.move(outside, true)
    await process_frame
    var terrain := _terrain_hashes(world)
    var basin := _basin_bytes(world)
    var pending_water: Dictionary = world._water_pending.duplicate(true)
    _check(basin.size() == 315 and basin.count(LIGHT_IDS.WATER) == 62,
        "Bacia natural de referência com 62 águas-fonte nas duas alturas")
    var distant := await _idle_reads(world)
    _check(distant == Vector3i.ZERO and not is_instance_valid(system.warning) and system.get_child_count() == 0,
        "Nenhum estado de apresentação ou consulta fora do lago")
    game.player.move(LAKE_SHORE, true)
    await process_frame
    var light_samples := _light_samples(LAKE_SHORE)
    var lighting := _lighting(world, light_samples)
    var idle := await _idle_reads(world)
    _check(idle == Vector3i.ZERO and system.get_child_count() == 1 and _tween_ids() == none
        and not is_instance_valid(system.warning) and not is_instance_valid(system.boss),
        "Altar em repouso sem ator, aviso, Tween ou consulta")
    if not _activate_baron(game):
        _check(false, "Invocação real do Barão não ocorreu")
        return
    var actor: Node3D = system.boss
    var arena: Dictionary = system.arena
    var start: Vector3 = arena.wave_from
    var end: Vector3 = arena.wave_to
    var feet := start.lerp(end, 0.63) - Vector3.UP * 0.30
    var side := Vector3(start.direction_to(end).z, 0.0, -start.direction_to(end).x)
    _check(system.duel_bounds.has_point(feet) and system.duel_bounds.has_point(feet + side * 1.2)
        and _wet_under(world, feet) and _wet_under(world, feet + side * 1.2),
        "Alvo da onda e pista de esquiva são reais e alagados")
    game.player.move(feet)
    var live := await _real_cue_cycle(game, actor, none)
    if live.is_empty():
        return
    actor.set_physics_process(false)
    var warn: Array = live.warn
    var stats := await _stress_cue(game, actor, warn, live.depth, none)
    if stats.is_empty():
        return
    var suspend := await _suspend_cues(game, actor, warn, live.depth, feet, none)
    await _dispose_cue(game, actor, warn, live.depth, outside, listeners, none, stats.ids)
    _check(light_samples.size() == 42 and _lighting(world, light_samples) == lighting
        and _terrain_hashes(world) == terrain and world.lighting_writes == 0 and world.desired_writes == 0,
        "42 luz/spawn/voxel e terreno intactos, sem escrita de água")
    _check(_basin_bytes(world) == basin and world._water_pending == pending_water,
        "As 62 fontes e todos os 315 voxels da bacia mantêm os mesmos bytes/filas")
    _check(_effects == 0 and _light_nodes_created == 0, "Sem colisores, Timer-nó, luz 3D ou partículas")
    node_added.disconnect(_count_effect)
    print("BARAO_CUE_WATER source_count=", basin.count(LIGHT_IDS.WATER), " water_sha256=", _cue_hash(basin),
        " terrain_sha256=", _cue_hash(terrain), " light_spawn_sha256=", _cue_hash(lighting),
        " effects=", _effects, " lights=", _light_nodes_created)
    print("BARAO_CUE_FINAL before=", _before_cue, " live=", live, " synthetic=", stats,
        " idle=", idle, " outside=", distant, " suspended=", suspend, " lighting=", light_samples.size(),
        " failures=", _failures)


func _real_cue_cycle(game: BaronFixture, actor: Node3D, none: Dictionary) -> Dictionary:
    var system := game.barao_encounter
    var world := game.world
    var state := {"warn": [], "fronts": [], "clears": 0, "bad": 0, "start": 0,
        "warning_tween": null, "stopped_pending_flush": 0, "first_arc": 0,
        "warning_frames": 0, "sweep_frames": 0, "nodes": {}, "meshes": {}}
    var mark := func(origin: Vector3, axis: Vector3, reach: float, width: float, seconds: float) -> void:
        state.warn = [origin, axis, reach, width, seconds]
        state.start = Engine.get_physics_frames()
        if not _cue_view_matches(system, state.warn, [], state.nodes, state.meshes):
            state.bad += 1
        elif not _before_cue:
            var warning_tween: Tween = system.warning.get("_animation")
            if warning_tween != null:
                state.warning_tween = weakref(warning_tween)
    var move := func(origin: Vector3, axis: Vector3, width: float, depth: float, progress: float) -> void:
        if state.fronts.is_empty():
            state.first_arc = Engine.get_physics_frames()
        var front := [origin, axis, width, depth, progress]
        var last := -1.0 if state.fronts.is_empty() else float(state.fronts[-1][4])
        state.fronts.append(front)
        var matches := _wave_contract(state.warn, front, last)
        var visual := _cue_view_matches(system, state.warn, front, state.nodes, state.meshes)
        var remaining := _tween_ids()
        var stopped := _check_tween_handoff(system.warning, state, remaining)
        if not matches or not visual or not stopped or remaining != none:
            state.bad += 1
            if state.bad <= 3:
                print("BARAO_CUE_BAD_FRONT ", state.fronts.size(), " contract=", matches,
                    " visual=", visual, " stopped=", stopped, " pending=", remaining.size())
    var clear := func() -> void: state.clears += 1
    actor.telegraph.connect(mark)
    actor.crest_advanced.connect(move)
    actor.cleared.connect(clear)
    for _i in 300:
        if not state.warn.is_empty():
            break
        await physics_frame
    if state.warn.is_empty() or not _wave_visible(system):
        _check(false, "Aviso físico não apareceu")
        return {}
    var cue := system.warning as MeshInstance3D
    var watch_id := cue.mesh.get_instance_id()
    var reads: Vector3i = world.counters()
    await create_timer(0.16).timeout
    var progress := _cue_progress(cue)
    var moving := _tween_ids()
    var pause_start := Engine.get_physics_frames()
    paused = true
    await create_timer(0.31, true).timeout
    state.warning_frames = Engine.get_physics_frames() - pause_start
    _check(actor.phase == &"windup" and state.fronts.is_empty() and _cue_progress(cue) == progress
        and _tween_ids() == moving and cue.mesh.get_instance_id() == watch_id and reads == world.counters(),
        "Pausa física do aviso conserva relógio, nó, malha e zero leituras")
    paused = false
    await create_timer(0.12).timeout
    var resumed := _cue_progress(cue)
    _check(_before_cue or (moving.size() == none.size() + 1 and progress > 0.0
            and resumed > progress and resumed <= 1.0 and _tween_ids() == moving),
        "Único Tween no aviso visível avança e não volta a zero ao retomar")
    for _i in 280:
        if state.fronts.size() >= 8:
            break
        await physics_frame
    if state.fronts.size() < 8:
        _check(false, "Crista física não progrediu")
        return {}
    var arc_count: int = state.fronts.size()
    var arc_id := cue.mesh.get_instance_id()
    var arc_progress := _cue_progress(cue)
    var arc_before: Vector3i = world.counters()
    pause_start = Engine.get_physics_frames()
    paused = true
    await create_timer(0.27, true).timeout
    state.sweep_frames = Engine.get_physics_frames() - pause_start
    _check(actor.phase == &"wave" and state.fronts.size() == arc_count and _cue_progress(cue) == arc_progress
        and _tween_ids() == none and cue.mesh.get_instance_id() == arc_id and arc_before == world.counters(),
        "Pausa na crista conserva o último sinal; sem Tween e sem varrer o mundo")
    paused = false
    for _i in 260:
        if actor.phase == &"exposed":
            break
        await physics_frame
    actor.telegraph.disconnect(mark)
    actor.crest_advanced.disconnect(move)
    actor.cleared.disconnect(clear)
    var windup_ticks: int = state.first_arc - state.start - state.warning_frames
    var end: Array = state.fronts[-1]
    print("BARAO_CUE_REAL_DETAILS phase=", actor.phase, " clears=", state.clears, " bad=", state.bad,
        " nodes=", state.nodes.size(), " meshes=", state.meshes.size(), " visible=", _wave_visible(system),
        " tweens=", _tween_ids().size(), " hits=", game.player.hits)
    _check(actor.phase == &"exposed" and state.clears == 1 and state.bad == 0
        and state.nodes.size() == 1 and state.meshes.size() == 2 and not _wave_visible(system)
        and absf(float(windup_ticks) / Engine.physics_ticks_per_second - float(state.warn[4])) <= 0.05
        and absf(float(state.warn[4]) - 1.16) < 0.001 and absf(float(end[4]) - 1.0) <= 0.002
        and _tween_ids() == none and game.player.hits == 1,
        "Ciclo físico mantém contrato/alcance/dano únicos e limpa após a crista")
    return {"warn": state.warn, "depth": end[3], "front_count": state.fronts.size(),
        "windup_ticks": windup_ticks, "hits": game.player.hits,
        "preservation_sha256": _cue_hash([state.warn, state.fronts]), "world_delta": world.counters() - reads,
        "stopped_tween_visible_until_flush": state.stopped_pending_flush}


func _check_tween_handoff(cue: Node3D, state: Dictionary, remaining: Dictionary) -> bool:
    if _before_cue:
        return true
    if not is_instance_valid(cue) or cue.get("_animation") != null or state.warning_tween == null:
        return false
    var original: Tween = state.warning_tween.get_ref()
    if original == null or not original.is_valid():
        return true
    if state.fronts.size() == 1 and not original.is_running():
        # SceneTree pode manter um Tween que terminou neste tick na lista até o
        # próximo flush. O dono já o limpou; não há callback/avanço na crista.
        remaining.erase(original.get_instance_id())
        state.stopped_pending_flush += 1
        return true
    # A partir do segundo sinal real o Tween antigo tem de estar inválido.
    return false


func _stress_cue(game: BaronFixture, actor: Node3D, warn: Array, depth: float, none: Dictionary) -> Dictionary:
    var system := game.barao_encounter
    var world := game.world
    var before: Vector3i = world.counters()
    var contacts: Dictionary = world.contacts.locations.duplicate()
    var nodes := {}
    var meshes := {}
    var views := {}
    var material_ids := {}
    var shader_ids := {}
    var warning_usec: Array[int] = []
    var sweep_usec: Array[int] = []
    var clear_usec: Array[int] = []
    var shown := 0
    var deallocated := 0
    var misses := 0
    for i in CUE_CYCLES:
        actor.phase = &"windup"
        var t := Time.get_ticks_usec()
        _publish_warn(actor, warn)
        warning_usec.append(Time.get_ticks_usec() - t)
        var view := system.warning as MeshInstance3D
        if not _cue_view_matches(system, warn, [], nodes, meshes):
            _check(false, "Aviso sintético não usou geometria/uniforms esperados")
            return {}
        var warning_id := view.mesh.get_instance_id()
        var material: Material = view.get_active_material(0)
        if material != null:
            material_ids[material.get_instance_id()] = true
            if material is ShaderMaterial:
                shader_ids[material.shader.get_instance_id()] = true
        if not views.has("warning"):
            views.warning = _measure_mesh(view)
        if _tween_ids().size() != none.size() + (0 if _before_cue else 1) or _cue_progress(view) != 0.0:
            misses += 1
        actor.phase = &"wave"
        var sweep_id := -1
        for k in CUE_SAMPLES:
            var p := (1.0 + k) / CUE_SAMPLES
            var front := _front_from_warning(warn, depth, p)
            t = Time.get_ticks_usec()
            _publish_front(actor, front)
            sweep_usec.append(Time.get_ticks_usec() - t)
            if not _cue_view_matches(system, warn, front, nodes, meshes):
                misses += 1
            var actual_id := view.mesh.get_instance_id()
            if sweep_id == -1:
                sweep_id = actual_id
            if actual_id != sweep_id or sweep_id == warning_id or _tween_ids() != none:
                misses += 1
            if not views.has("sweep"):
                views.sweep = _measure_mesh(view)
        shown += int(view.is_visible_in_tree() and view.get_child_count() == 0
            and not view.is_physics_processing() and not view.is_processing())
        t = Time.get_ticks_usec()
        actor.cleared.emit()
        clear_usec.append(Time.get_ticks_usec() - t)
        deallocated += int(not _wave_visible(system) and _tween_ids() == none)
        # Permite que a SceneTree retire referências já invalidadas. As chamadas
        # medidas nunca incluem esta espera nem criam um ataque independente.
        if i % 16 == 15:
            await physics_frame
    var readings: Vector3i = world.counters() - before
    _check(misses == 0 and shown == CUE_CYCLES and deallocated == CUE_CYCLES and readings == Vector3i.ZERO
        and world.contacts.locations == contacts and nodes.size() == 1 and meshes.size() == 2
        and material_ids.size() == 1 and shader_ids.size() == (0 if _before_cue else 1),
        "224 avisos/limpezas e 3584 avanços: 1 nó, 2 malhas estáticas, mesmos recursos e zero leituras")
    _check(int(views.warning.tris) == 24 and int(views.sweep.tris) == 6
        and int(views.warning.surfaces) == 1 and int(views.sweep.surfaces) == 1,
        "Limites de topologia de um lote/superfície por etapa")
    print("BARAO_CUE_MESH_WARN ", views.warning)
    print("BARAO_CUE_MESH_SWEEP ", views.sweep)
    return {"cycles": CUE_CYCLES, "sweeps": CUE_CYCLES * CUE_SAMPLES, "reads": readings, "nodes": nodes.size(),
        "meshes": meshes.size(), "materials": material_ids.size(), "shaders": shader_ids.size(),
        "warning_p50_p95_us": _percentiles(warning_usec), "sweep_p50_p95_us": _percentiles(sweep_usec),
        "clear_p50_p95_us": _percentiles(clear_usec), "ids": {
            "warning": views.warning.id, "sweep": views.sweep.id}}


func _suspend_cues(game: BaronFixture, actor: Node3D, warn: Array, depth: float, feet: Vector3,
        none: Dictionary) -> Vector3i:
    var system := game.barao_encounter
    var world := game.world
    var around := Vector3(system.duel_bounds.end.x + 0.18, feet.y, feet.z)
    var before: Vector3i = world.counters()
    var reused := {}
    var defects := 0
    for _i in CUE_SUSPENDS:
        actor.phase = &"windup"
        _publish_warn(actor, warn)
        if not is_instance_valid(system.warning):
            _check(false, "Reentrada não manteve aviso reusável")
            break
        reused[system.warning.get_instance_id()] = true
        game.player.move(around)
        if (system.boss != actor or actor.is_physics_processing() or _wave_visible(system)
                or world.contacts.locations.size() != 0 or _tween_ids() != none):
            defects += 1
        actor.phase = &"windup"
        _publish_warn(actor, warn)
        actor.phase = &"wave"
        _publish_front(actor, _front_from_warning(warn, depth, 0.15))
        if _wave_visible(system) or _tween_ids() != none:
            defects += 1
        game.player.move(feet)
        if system.boss != actor or not actor.is_physics_processing() or world.contacts.locations.size() != 1:
            defects += 1
        actor.set_physics_process(false)
        await process_frame
    var readings: Vector3i = world.counters() - before
    _check(defects == 0 and readings == Vector3i.ZERO and reused.size() == 1,
        "12 suspensões/reentradas: não vaza Tween ou contato; sinais durante suspensão ignorados")
    return readings


func _dispose_cue(game: BaronFixture, actor: Node3D, warn: Array, depth: float, outside: Vector3,
        listeners: Array[int], none: Dictionary, ids: Dictionary) -> void:
    var system := game.barao_encounter
    actor.phase = &"windup"
    _publish_warn(actor, warn)
    var prior: Node3D = system.warning
    if not is_instance_valid(prior):
        _check(false, "Sem aviso para validar retirada")
        return
    game.player.move(outside, true)
    _check(_tween_ids() == none and not _wave_visible(system) and game.world.contacts.locations.is_empty(),
        "Sair durante o preparo cancela de imediato")
    await process_frame
    _check(not is_instance_valid(prior) and not is_instance_valid(actor) and system.get_child_count() == 0
        and _signal_counts(game) == listeners and await _idle_reads(game.world) == Vector3i.ZERO,
        "Sair desaloca os nós e não acumula callbacks ou consultas")
    game.player.move(LAKE_SHORE, true)
    await process_frame
    if not _activate_baron(game):
        _check(false, "Barão não voltou após a saída")
        return
    var final: Node3D = system.boss
    final.set_physics_process(false)
    final.phase = &"windup"
    _publish_warn(final, warn)
    var view := system.warning as MeshInstance3D
    if not is_instance_valid(view):
        _check(false, "Reentrada não criou novo aviso")
        return
    var reused: bool = view.mesh.get_instance_id() == ids.warning
    final.phase = &"wave"
    _publish_front(final, _front_from_warning(warn, depth, 0.15))
    _check(reused and view.mesh.get_instance_id() == ids.sweep, "Reconstruir nó do duelo mantém os dois recursos estáticos")
    game.stats.dead = true
    game.stats.died.emit()
    await process_frame
    _check(not is_instance_valid(view) and not is_instance_valid(final) and _tween_ids() == none and game.saves == 0
        and game.world.contacts.locations.is_empty() and _signal_counts(game) == listeners
        and await _idle_reads(game.world) == Vector3i.ZERO,
        "Derrota na crista solta o ator/aviso; zero gravações, callbacks novos ou ocupação fora do duelo")


func _front_from_warning(warn: Array, depth: float, progress: float) -> Array:
    var center: Vector3 = warn[0] + warn[1] * (depth + progress * (float(warn[2]) - 2.0 * depth))
    return [center, warn[1], warn[3], depth, progress]


func _wave_contract(warn: Array, front: Array, prior: float) -> bool:
    if warn.size() != 5:
        return false
    var progress := float(front[4])
    var expected := _front_from_warning(warn, front[3], progress)
    return (front[0].distance_to(expected[0]) < 0.006 and front[1].is_equal_approx(expected[1])
        and absf(front[2] - expected[2]) < 0.001 and absf(float(front[3]) - 0.30) < 0.001
        and progress >= prior and progress >= 0.0 and progress <= 1.0)


func _cue_view_matches(system: Node3D, warn: Array, front: Array, nodes: Dictionary, meshes: Dictionary) -> bool:
    var advancing := not front.is_empty()
    var payload := front if advancing else warn
    var width: float = payload[2] if advancing else payload[3]
    var length: float = payload[3] if advancing else payload[2]
    if not _matches_visual(system, payload[0], payload[1], width, length, advancing):
        return false
    var view := system.warning as MeshInstance3D
    nodes[view.get_instance_id()] = true
    meshes[view.mesh.get_instance_id()] = true
    if _before_cue:
        return true
    var active_crest: Variant = view.material_override.get_shader_parameter("crest")
    var colored_section: bool = active_crest == true if advancing else (active_crest == false or active_crest == null)
    return colored_section and absf(_cue_progress(view) - (float(payload[4]) if advancing else 0.0)) < 0.002


func _measure_mesh(view: MeshInstance3D) -> Dictionary:
    var mesh := view.mesh as ArrayMesh
    return {"id": mesh.get_instance_id(), "surfaces": mesh.get_surface_count(),
        "verts": mesh.surface_get_array_len(0), "tris": _tris(mesh), "data_sha256": _cue_hash(mesh.surface_get_arrays(0))}


func _cue_hash(value: Variant) -> String:
    var context := HashingContext.new()
    context.start(HashingContext.HASH_SHA256)
    context.update(var_to_bytes(value))
    return context.finish().hex_encode()


func _publish_warn(actor: Node3D, warn: Array) -> void:
    actor.telegraph.emit(warn[0], warn[1], warn[2], warn[3], warn[4])


func _publish_front(actor: Node3D, front: Array) -> void:
    actor.crest_advanced.emit(front[0], front[1], front[2], front[3], front[4])


func _cue_progress(view: MeshInstance3D) -> float:
    if _before_cue:
        return 0.0
    var mat := view.material_override as ShaderMaterial
    return float(mat.get_shader_parameter("travel")) if mat != null else -1.0


func _tween_ids() -> Dictionary:
    var out := {}
    for tween: Tween in get_processed_tweens():
        if is_instance_valid(tween) and tween.is_valid():
            out[tween.get_instance_id()] = true
    return out


func _idle_reads(world: Node) -> Vector3i:
    var before: Vector3i = world.counters()
    await create_timer(0.12).timeout
    return world.counters() - before


func _basin_bytes(world: Node) -> PackedByteArray:
    var bytes := PackedByteArray()
    for y in range(POOL_LO.y, POOL_HI.y + 1):
        for z in range(POOL_LO.z, POOL_HI.z + 1):
            for x in range(POOL_LO.x, POOL_HI.x + 1):
                bytes.append(world.get_block(x, y, z))
    return bytes


func _count_effect(node: Node) -> void:
    if node is Timer or node is CPUParticles3D or node is GPUParticles3D or node is CollisionObject3D:
        _effects += 1
