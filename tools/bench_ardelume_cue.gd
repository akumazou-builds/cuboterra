extends "res://tools/bench_ardelume.gd"
## Godot 4.7.2 --headless -s tools/bench_ardelume_cue.gd [-- --before-cue]
## Física de tempo real + eventos sintéticos no controlador, sem save ou FPS.
const CUE_CYCLES := 224
const CUE_SAMPLES := 16
const CUE_SUSPENDS := 12

var _before_cue := false


func _exercise_ember(game: EmberFixture) -> void:
    _before_cue = "--before-cue" in OS.get_cmdline_user_args()
    var system := game.ardelume_encounter
    var world := game.world
    var listeners := _signal_counts(game)
    var outside := FURNACE_ENTRY + Vector3.UP * 64.0
    var none := _tween_ids()
    game.player.move(outside, true)
    await process_frame
    var terrain := _terrain_hashes(world)
    var distant := await _idle_reads(world)
    _check(distant == Vector3i.ZERO and not is_instance_valid(system.warning) and system.get_child_count() == 0,
        "Nenhum estado de apresentação ou consulta fora da Fornalha")
    game.player.move(FURNACE_ENTRY, true)
    await process_frame
    var light_samples := _ember_light_samples(game.root_grotto.plan, FURNACE_ENTRY)
    var lighting := _lighting(world, light_samples)
    var idle := await _idle_reads(world)
    _check(idle == Vector3i.ZERO and system.get_child_count() == 1 and _tween_ids() == none
        and not is_instance_valid(system.warning) and not is_instance_valid(system.boss),
        "Altar em repouso sem ator, aviso, Tween ou consulta")
    if not _activate_ember(game):
        _check(false, "Invocação real do Ardelume não ocorreu")
        return
    var actor: Node3D = system.boss
    var arena: Dictionary = system.arena
    var walkable := _arena_cells(world, arena.bounds, floori(arena.fan_origin.y))
    var feet := _front_floor(arena.fan_origin, arena.fan_axis, walkable)
    if not feet.is_finite():
        _check(false, "Não há pé certificado na área física")
        return
    game.player.move(feet)
    var live := await _real_cue_cycle(game, actor, none)
    if live.is_empty():
        return
    actor.set_physics_process(false)
    var warn: Array = live.warn
    var stats := _stress_cue(game, actor, warn, none)
    if stats.is_empty():
        return
    var suspend := await _suspend_cues(game, actor, warn, feet, none)
    await _dispose_cue(game, actor, warn, outside, listeners, none, stats.ids)
    _check(light_samples.size() == 42 and _lighting(world, light_samples) == lighting
        and _terrain_hashes(world) == terrain and world.lighting_writes == 0 and world.desired_writes == 0,
        "42 luz/spawn/voxel e terreno intactos, sem escrita de blocos de fogo")
    print("ARDELUME_CUE_FINAL before=", _before_cue, " live=", live, " synthetic=", stats,
        " idle=", idle, " outside=", distant, " suspended=", suspend, " lighting=", light_samples.size(),
        " failures=", _failures)


func _real_cue_cycle(game: EmberFixture, actor: Node3D, none: Dictionary) -> Dictionary:
    var system := game.ardelume_encounter
    var world := game.world
    var state := {"warn": [], "fronts": [], "clears": 0, "bad": 0, "start": 0,
        "warning_tween": null, "stopped_pending_flush": 0, "first_arc": 0,
        "warning_frames": 0, "sweep_frames": 0, "nodes": {}, "meshes": {}}
    var mark := func(origin: Vector3, axis: Vector3, reach: float, angle: float, seconds: float) -> void:
        state.warn = [origin, axis, reach, angle, seconds]
        state.start = Engine.get_physics_frames()
        if not _cue_view_matches(system, state.warn, [], state.nodes, state.meshes):
            state.bad += 1
        elif not _before_cue:
            var warning_tween: Tween = system.warning.get("_animation")
            if warning_tween != null:
                state.warning_tween = weakref(warning_tween)
    var move := func(origin: Vector3, axis: Vector3, inner: float, outer: float,
            angle: float, progress: float) -> void:
        if state.fronts.is_empty():
            state.first_arc = Engine.get_physics_frames()
        var front := [origin, axis, inner, outer, angle, progress]
        var last := -1.0 if state.fronts.is_empty() else float(state.fronts[-1][3])
        state.fronts.append(front)
        var matches := _arc_matches(state.warn, front, last)
        var visual := _cue_view_matches(system, state.warn, front, state.nodes, state.meshes)
        var remaining := _tween_ids()
        var stopped := _check_tween_handoff(system.warning, state, remaining)
        if not matches or not visual or not stopped or remaining != none:
            state.bad += 1
            if state.bad <= 3:
                print("ARDELUME_CUE_BAD_FRONT ", state.fronts.size(), " contract=", matches,
                    " visual=", visual, " stopped=", stopped, " pending=", remaining.size())
    var clear := func() -> void: state.clears += 1
    actor.telegraph.connect(mark)
    actor.sweep_advanced.connect(move)
    actor.cleared.connect(clear)
    for _i in 300:
        if not state.warn.is_empty():
            break
        await physics_frame
    if state.warn.is_empty() or not _overlay_visible(system):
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
    _check(actor.phase == &"sweep" and state.fronts.size() == arc_count and _cue_progress(cue) == arc_progress
        and _tween_ids() == none and cue.mesh.get_instance_id() == arc_id and arc_before == world.counters(),
        "Pausa na crista conserva o último sinal; sem Tween e sem varrer o mundo")
    paused = false
    for _i in 260:
        if actor.phase == &"exposed":
            break
        await physics_frame
    actor.telegraph.disconnect(mark)
    actor.sweep_advanced.disconnect(move)
    actor.cleared.disconnect(clear)
    var windup_ticks: int = state.first_arc - state.start - state.warning_frames
    var end: Array = state.fronts[-1]
    print("ARDELUME_CUE_REAL_DETAILS phase=", actor.phase, " clears=", state.clears, " bad=", state.bad,
        " nodes=", state.nodes.size(), " meshes=", state.meshes.size(), " visible=", _overlay_visible(system),
        " tweens=", _tween_ids().size(), " hits=", game.player.hits)
    _check(actor.phase == &"exposed" and state.clears == 1 and state.bad == 0
        and state.nodes.size() == 1 and state.meshes.size() == 2 and not _overlay_visible(system)
        and absf(float(windup_ticks) / Engine.physics_ticks_per_second - float(state.warn[4])) <= 0.05
        and absf(float(end[3]) - float(state.warn[2])) <= 0.002
        and _tween_ids() == none and game.player.hits == 1,
        "Ciclo físico mantém contrato/alcance/dano únicos e limpa após a crista")
    return {"warn": state.warn, "front_count": state.fronts.size(), "windup_ticks": windup_ticks, "hits": game.player.hits,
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


func _stress_cue(game: EmberFixture, actor: Node3D, warn: Array, none: Dictionary) -> Dictionary:
    var system := game.ardelume_encounter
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
        material_ids[view.material_override.get_instance_id()] = true
        shader_ids[view.material_override.shader.get_instance_id()] = true
        if not views.has("warning"):
            views.warning = _measure_mesh(view)
        if _tween_ids().size() != none.size() + (0 if _before_cue else 1) or _cue_progress(view) != 0.0:
            misses += 1
        actor.phase = &"sweep"
        var sweep_id := -1
        for k in CUE_SAMPLES:
            var outer := float(warn[2]) * (1.0 + k) / CUE_SAMPLES
            var inner := maxf(0.0, outer - 0.58)
            var p := outer / float(warn[2])
            var front: Array = [warn[0], warn[1], inner, outer, warn[3], p]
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
        deallocated += int(not _overlay_visible(system) and _tween_ids() == none)
    var readings: Vector3i = world.counters() - before
    _check(misses == 0 and shown == CUE_CYCLES and deallocated == CUE_CYCLES and readings == Vector3i.ZERO
        and world.contacts.locations == contacts and nodes.size() == 1 and meshes.size() == 2
        and material_ids.size() == 1 and shader_ids.size() == 1,
        "224 avisos/limpezas e 3584 avanços: 1 nó, 2 malhas estáticas, mesmos recursos e zero leituras")
    _check(int(views.warning.tris) == (196 if _before_cue else 32) and int(views.sweep.tris) == 192,
        "Comparação do orçamento de triângulos dos dois recursos")
    print("ARDELUME_CUE_MESH_WARN ", views.warning)
    print("ARDELUME_CUE_MESH_SWEEP ", views.sweep)
    return {"cycles": CUE_CYCLES, "sweeps": CUE_CYCLES * CUE_SAMPLES, "reads": readings, "nodes": nodes.size(),
        "meshes": meshes.size(), "materials": material_ids.size(), "shaders": shader_ids.size(),
        "warning_p50_p95_us": _percentiles(warning_usec), "sweep_p50_p95_us": _percentiles(sweep_usec),
        "clear_p50_p95_us": _percentiles(clear_usec), "ids": {
            "warning": views.warning.id, "sweep": views.sweep.id}}


func _suspend_cues(game: EmberFixture, actor: Node3D, warn: Array, feet: Vector3,
        none: Dictionary) -> Vector3i:
    var system := game.ardelume_encounter
    var world := game.world
    var around := _outside_arena(game, system.duel_bounds, feet)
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
        if (system.boss != actor or actor.is_physics_processing() or _overlay_visible(system)
                or world.contacts.locations.size() != 0 or _tween_ids() != none):
            defects += 1
        actor.phase = &"windup"
        _publish_warn(actor, warn)
        actor.phase = &"sweep"
        _publish_front(actor, [warn[0], warn[1], 0.0, 0.4, warn[3], 0.4 / float(warn[2])])
        if _overlay_visible(system) or _tween_ids() != none:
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


func _dispose_cue(game: EmberFixture, actor: Node3D, warn: Array, outside: Vector3, listeners: Array[int],
        none: Dictionary, ids: Dictionary) -> void:
    var system := game.ardelume_encounter
    actor.phase = &"windup"
    _publish_warn(actor, warn)
    var prior: Node3D = system.warning
    if not is_instance_valid(prior):
        _check(false, "Sem aviso para validar retirada")
        return
    game.player.move(outside, true)
    _check(_tween_ids() == none and not _overlay_visible(system) and game.world.contacts.locations.is_empty(),
        "Sair durante o preparo cancela de imediato")
    await process_frame
    _check(not is_instance_valid(prior) and not is_instance_valid(actor) and system.get_child_count() == 0
        and _signal_counts(game) == listeners and await _idle_reads(game.world) == Vector3i.ZERO,
        "Sair desaloca os nós e não acumula callbacks ou consultas")
    game.player.move(FURNACE_ENTRY, true)
    await process_frame
    if not _activate_ember(game):
        _check(false, "Ardelume não voltou após a saída")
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
    final.phase = &"sweep"
    _publish_front(final, [warn[0], warn[1], 0.0, 0.4, warn[3], 0.4 / float(warn[2])])
    _check(reused and view.mesh.get_instance_id() == ids.sweep, "Reconstruir nó do duelo mantém os dois recursos estáticos")
    game.stats.dead = true
    game.stats.died.emit()
    await process_frame
    _check(not is_instance_valid(view) and not is_instance_valid(final) and _tween_ids() == none and game.saves == 0
        and game.world.contacts.locations.is_empty() and _signal_counts(game) == listeners
        and await _idle_reads(game.world) == Vector3i.ZERO,
        "Derrota na crista solta o ator/aviso; zero gravações, callbacks novos ou ocupação fora do duelo")


func _cue_view_matches(system: Node3D, warn: Array, front: Array, nodes: Dictionary, meshes: Dictionary) -> bool:
    if not _fan_geometry(system, warn, front, nodes, meshes):
        return false
    var view := system.warning as MeshInstance3D
    if _before_cue:
        return true
    var crest: Variant = view.material_override.get_shader_parameter("crest")
    return (crest == null or crest == false) if front.is_empty() else crest == true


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
    actor.sweep_advanced.emit(front[0], front[1], front[2], front[3], front[4], front[5])


func _cue_progress(view: MeshInstance3D) -> float:
    return float(view.material_override.get_shader_parameter("travel"))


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
