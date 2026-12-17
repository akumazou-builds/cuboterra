extends "res://tools/bench_vitral.gd"
## Godot 4.7.2 --headless -s tools/bench_vitral_cue.gd [-- --baseline]
## Aciona a cena/controller reais, acompanha um ciclo efetivo do ator e
## estressa os sinais da cue sem repetir combate. CPU local, não FPS/GPU.
const CUE_IDS = preload("res://scripts/core/ids.gd")
const ITERATIONS := 224
const SUSPENSIONS := 12

var _effect_nodes := 0
var _baseline := false


func _run() -> void:
    _baseline = "--baseline" in OS.get_cmdline_user_args()
    root.get_node("Sfx").stop_playback()
    _boss_script = load(BOSS_PATH)
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD
    if _world_script.reload() != OK:
        _check(false, "Não carregou a instrumentação da bancada")
        quit(1)
        return
    var game := _fixture()
    if is_instance_valid(game.vitral_encounter):
        node_added.connect(_trace_cue)
        await _exercise_cue(game)
        node_added.disconnect(_trace_cue)
    game.queue_free()
    await process_frame
    await create_timer(0.15).timeout
    _check(_effect_nodes == 0 and _light_nodes_created == 0,
        "Sem timer-nó, partículas, corpos de colisão ou Light3D no ciclo da cue")
    print("VITRAL_CUE_RESULT effects=", _effect_nodes, " lights=", _light_nodes_created, " failures=", _failures)
    quit(int(_failures != 0))


func _trace_cue(node: Node) -> void:
    _trace_light(node)
    if node is Timer or node is GPUParticles3D or node is CPUParticles3D or node is CollisionObject3D:
        _effect_nodes += 1


func _exercise_cue(game: VitralFixture) -> void:
    var world := game.world
    var encounter := game.vitral_encounter
    var above := CRYSTAL_FEET + Vector3.UP * 64.0
    var none := _tween_ids()
    var signals := _signal_counts(game)
    game.player.move(above, true)
    var original_terrain := _terrain_hashes(world)
    var points := _light_points(world, game.root_grotto.plan, Vector3i(CRYSTAL_FEET.floor()))
    var light := _lighting(world, points)
    var outside := await _quiet_cue(world)
    _check(outside == Vector3i.ZERO and _visible_count(encounter) == 0 and _tween_ids() == none,
        "Fora da Catedral não há cue, tween, scans ou contato de combate")
    game.player.move(CRYSTAL_FEET, true)
    await process_frame
    if not is_instance_valid(encounter.pedestal):
        _check(false, "Catedral de referência sem pedestal")
        return
    var idle := await _quiet_cue(world)
    _check(idle == Vector3i.ZERO and not is_instance_valid(encounter.warning)
        and _tween_ids() == none and world.contacts.locations.is_empty(),
        "Repouso no altar não cria efeitos, consultas ou contato")
    if not _invocar(game, encounter.pedestal.global_position):
        _check(false, "Mira física não invocou o Vitral")
        return
    var actor: Node3D = encounter.boss
    var pose := _target(world, encounter.duel_bounds, actor.global_position)
    game.player.move(pose)
    var natural := await _actual_cycle(game, actor)
    if natural.is_empty():
        return
    actor.set_physics_process(false)
    var original_actor := _mesh_ids(actor)
    var before: Vector3i = world.counters()
    var before_contacts: Dictionary = world.contacts.locations.duplicate()
    var stable_keys := {"nodes": {}, "meshes": {}, "materials": {}, "shaders": {}, "triangles": 0, "vertices": 0}
    var starts: Array[int] = []
    var stops: Array[int] = []
    var center: Vector3 = natural.center
    var reach: float = natural.reach
    var exposed_width: float = natural.width
    var begin := 0
    for i in ITERATIONS:
        begin = Time.get_ticks_usec()
        actor.telegraph.emit(center, reach, exposed_width, 0.30)
        starts.append(Time.get_ticks_usec() - begin)
        var visual := encounter.warning as MeshInstance3D
        _check(_matches(visual, center, reach, exposed_width, false, stable_keys) and _visible_count(encounter) == 1
            and _ticking(visual) == 0 and _tween_ids().size() == none.size() + (0 if _baseline else 1),
            "Show reutiliza um aviso sem processo e com só a animação finita")
        begin = Time.get_ticks_usec()
        if i % 2 == 1:
            actor.refraction_at.emit(center, reach, exposed_width)
            _check(_matches(visual, center, reach, exposed_width, true, stable_keys)
                and _tween_ids() == none, "Impacto preserva área e cancela o scheduler do aviso")
        actor.telegraph_cleared.emit()
        stops.append(Time.get_ticks_usec() - begin)
        _check(not _visible_warning(encounter) and _tween_ids() == none, "Clear esconde e cancela a animação")
        if i % 16 == 15:
            await process_frame
    var stress_reads: Vector3i = world.counters() - before
    _check(stress_reads == Vector3i.ZERO and world.contacts.locations == before_contacts,
        "Os 224 ciclos do cue não tocam chunks, voxels, contatos ou luz")
    _check(stable_keys.nodes.size() == 1 and stable_keys.meshes.size() == 1
        and stable_keys.materials.size() == 2 and stable_keys.shaders.size() == (0 if _baseline else 1)
        and stable_keys.triangles == (64 if _baseline else 10)
        and stable_keys.vertices == (112 if _baseline else 12) and original_actor == _mesh_ids(actor),
        "Um nó, uma malha indexada e duas tintas, sem recriar as peças do Vitral")

    var paused := await _pause_cue(actor, encounter, center, reach, exposed_width, none)
    _check(paused, "A pausa real congela o progresso; voltar avança e o aviso termina sem ficar agendado")
    var bounds: AABB = encounter.duel_bounds
    var beside := _outside_vitral(bounds, pose, game.root_grotto.plan.center)
    var pause_ids: Array = stable_keys.nodes.keys()
    before = world.counters()
    for i in SUSPENSIONS:
        actor.telegraph.emit(center, reach, exposed_width, 0.35)
        game.player.move(beside)
        _check(not _visible_warning(encounter) and _tween_ids() == none and not actor.is_physics_processing()
            and world.contacts.locations.is_empty(), "Sair só da arena cancela aviso e contato")
        actor.telegraph.emit(center, reach, exposed_width, 0.35)
        _check(not _visible_warning(encounter) and _tween_ids() == none,
            "Sinal antigo de ator suspenso não reabre aviso")
        game.player.move(pose)
        _check(actor.is_physics_processing() and encounter.boss == actor and world.contacts.locations.size() == 1,
            "Retomar reusa ator, contato único")
        actor.set_physics_process(false)
        actor.telegraph.emit(center, reach, exposed_width, 0.35)
        _check(_visible_warning(encounter) and encounter.warning.get_instance_id() in pause_ids,
            "Reentrada reusa o nó visual anterior")
        actor.telegraph_cleared.emit()
        await process_frame
    var suspend_reads: Vector3i = world.counters() - before
    _check(suspend_reads == Vector3i.ZERO, "Suspender/retomar dentro da Catedral não usa voxels/chunks/colunas")
    await _disposals(game, actor, center, reach, exposed_width, none, above, signals)
    await _victory_disposal(game, none)
    _check(original_terrain == _terrain_hashes(world) and light == _lighting(world, points)
        and points.size() == 42 and world.desired_writes == 0 and world.lighting_writes == 0,
        "42 valores inteiros de luz/spawn e bytes/alturas/tochas não mudam")
    print("VITRAL_CUE_METRICS baseline=", _baseline, " natural=", natural, " driver_cycles=", ITERATIONS,
        " real_pauses=1 suspensions=", SUSPENSIONS, " node_count=", stable_keys.nodes.size(),
        " mesh_resources=", stable_keys.meshes.size(), " material_resources=", stable_keys.materials.size(),
        " shader_resources=", stable_keys.shaders.size(), " triangles=", stable_keys.triangles,
        " vertices=", stable_keys.vertices,
        " start_p50_p95_us=", _percentiles(starts), " stop_or_impact_p50_p95_us=", _percentiles(stops),
        " idle=", idle, " outside=", outside, " fake_signal_only_voxel_reads=", stress_reads,
        " suspended_reentries_reads=", suspend_reads, " integer_light_spawn_samples=", points.size())


func _actual_cycle(game: VitralFixture, actor: Node3D) -> Dictionary:
    var encounter := game.vitral_encounter
    var trace := {"center": Vector3.INF, "reach": 0.0, "width": 0.0}
    var heard := {"warn": 0, "impact": 0, "same": true}
    actor.telegraph.connect(func(center: Vector3, reach: float, width: float, _s: float) -> void:
        trace.center = center
        trace.reach = reach
        trace.width = width
        heard.warn += 1
    )
    actor.refraction_at.connect(func(center: Vector3, reach: float, width: float) -> void:
        if heard.warn > 0:
            heard.impact += 1
            heard.same = (_visible_warning(encounter) and center.is_equal_approx(trace.center)
                and is_equal_approx(reach, trace.reach) and is_equal_approx(width, trace.width))
    )
    var covered_cycle := false
    for _i in 500:
        if heard.impact > 0 and actor.phase == &"exposed":
            covered_cycle = true
            break
        await physics_frame
    _check(covered_cycle and heard.warn >= 1 and heard.same and not _visible_warning(encounter)
        and world_contacts_one(game), "Ator real passa por aviso, mesma refração e exposição; um contato")
    if not covered_cycle:
        return {}
    return {"center": trace.center, "reach": trace.reach, "width": trace.width}


func world_contacts_one(game: VitralFixture) -> bool:
    return game.world.contacts.locations.size() == 1


func _pause_cue(actor: Node3D, encounter: Node3D, center: Vector3, reach: float, width: float, none: Dictionary) -> bool:
    actor.telegraph.emit(center, reach, width, 0.30)
    var cue := encounter.warning as MeshInstance3D
    if cue == null:
        return false
    await create_timer(0.075).timeout
    var progress := _progress(cue)
    var live_animations := _tween_ids()
    actor.telegraph.emit(center, reach, width, 0.30)
    var no_restart := live_animations == _tween_ids() and _progress(cue) == progress
    paused = true
    await create_timer(0.10, true).timeout
    var fixed := _progress(cue)
    paused = false
    await create_timer(0.065).timeout
    var later := _progress(cue)
    await create_timer(0.22).timeout
    var completed := _progress(cue)
    var no_tween := _tween_ids() == none
    actor.telegraph_cleared.emit()
    var tracked := progress > 0.0 and fixed == progress and later > fixed and completed >= 0.99
    return (_baseline or (tracked and no_restart)) and no_tween and not _visible_warning(encounter)


func _progress(visual: MeshInstance3D) -> float:
    if visual.material_override is ShaderMaterial:
        return float(visual.material_override.get_shader_parameter("warning_progress"))
    return 0.0


func _matches(visual: MeshInstance3D, center: Vector3, reach: float, width: float, impact: bool,
        keys: Dictionary) -> bool:
    if visual == null or not visual.visible or not visual.mesh is ArrayMesh or visual.mesh.get_surface_count() != 1:
        return false
    if absf(visual.global_position.x - center.x) > 0.002 or absf(visual.global_position.z - center.z) > 0.002:
        return false
    if visual.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF or visual.get_child_count() != 0:
        return false
    keys.nodes[visual.get_instance_id()] = true
    keys.materials[visual.material_override.get_instance_id()] = true
    if not _baseline:
        var ink := visual.material_override as ShaderMaterial
        if (ink == null or absf(ink.get_shader_parameter("half_length") - reach) > 0.002
                or absf(ink.get_shader_parameter("half_width") - width) > 0.002):
            return false
        if bool(ink.get_shader_parameter("refraction")) != impact:
            return false
        keys.shaders[ink.shader.get_instance_id()] = true
    var mesh_uid := visual.mesh.get_instance_id()
    if keys.meshes.has(mesh_uid):
        return true
    keys.meshes[mesh_uid] = true
    var mesh := visual.mesh as ArrayMesh
    keys.triangles = _tris(mesh)
    keys.vertices = mesh.surface_get_array_len(0)
    var arrays := mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var min_x := INF
    var max_x := -INF
    var min_z := INF
    var max_z := -INF
    for point: Vector3 in vertices:
        if not ((absf(point.x) <= reach + 0.002 and absf(point.z) <= width + 0.002)
                or (absf(point.z) <= reach + 0.002 and absf(point.x) <= width + 0.002)):
            return false
        min_x = minf(min_x, point.x)
        max_x = maxf(max_x, point.x)
        min_z = minf(min_z, point.z)
        max_z = maxf(max_z, point.z)
    return maxf(absf(min_x + reach), maxf(absf(min_z + reach),
        maxf(absf(max_x - reach), absf(max_z - reach)))) < 0.002


func _tween_ids() -> Dictionary:
    var ids := {}
    for tween: Tween in get_processed_tweens():
        if tween != null and tween.is_valid():
            ids[tween.get_instance_id()] = true
    return ids


func _visible_count(encounter: Node) -> int:
    if not is_instance_valid(encounter.warning):
        return 0
    var warning: Node3D = encounter.warning
    return int(warning.is_visible_in_tree())


func _quiet_cue(world: Node) -> Vector3i:
    var before: Vector3i = world.counters()
    await create_timer(0.10).timeout
    return world.counters() - before


func _outside_vitral(bounds: AABB, at: Vector3, hall: Vector3i) -> Vector3:
    var options := [Vector3(bounds.position.x - 0.15, at.y, at.z), Vector3(bounds.end.x + 0.15, at.y, at.z),
        Vector3(at.x, at.y, bounds.position.z - 0.15), Vector3(at.x, at.y, bounds.end.z + 0.15)]
    var best := INF
    var result := Vector3.ZERO
    for point: Vector3 in options:
        var gap := Vector2(point.x - hall.x, point.z - hall.z).length_squared()
        if gap < best:
            best = gap
            result = point
    return result


func _disposals(game: VitralFixture, current: Node3D, center: Vector3, reach: float, width: float,
        none: Dictionary, above: Vector3, signals: Array[int]) -> void:
    var world := game.world
    var encounter := game.vitral_encounter
    var initial: Dictionary = encounter.arena.duplicate(true)
    var step := Vector3i(Vector3(initial.approach).floor()) - Vector3i.UP
    var key := Vector2i(step.x >> 4, step.z >> 4)
    var chunk = world.chunks[key]
    var index := (step.x & 15) + ((step.z & 15) << 4) + (step.y << 8)
    var block: int = chunk.blocks[index]
    current.telegraph.emit(center, reach, width, 0.40)
    var original := encounter.warning as MeshInstance3D
    _check(is_instance_valid(original) and _visible_warning(encounter), "Invalidação ocorre com cue aparecendo")
    var shared_id := original.mesh.get_instance_id() if is_instance_valid(original) else -1
    var before: Vector3i = world.counters()
    chunk.blocks[index] = CUE_IDS.AIR
    world.block_changed.emit(step, block, CUE_IDS.AIR)
    var invalidation: Vector3i = world.counters() - before
    _check(block != CUE_IDS.AIR and invalidation.x == 0 and invalidation.y > 0 and invalidation.y < 5000
        and not _visible_warning(encounter) and _tween_ids() == none and world.contacts.locations.is_empty(),
        "Mudança relevante de apoio invalida o palco e encerra a animação no próprio callback")
    await process_frame
    _check(not is_instance_valid(original) and not is_instance_valid(current),
        "A invalidação desalocou cue e ator antigos")
    chunk.blocks[index] = block
    world.block_changed.emit(step, CUE_IDS.AIR, block)
    game.player.move(above, true)
    await process_frame
    game.player.move(CRYSTAL_FEET, true)
    await process_frame
    if not is_instance_valid(encounter.pedestal) or not _invocar(game, encounter.pedestal.global_position):
        _check(false, "Reparar apoio e voltar permite tentar de novo")
        return
    var actor: Node3D = encounter.boss
    actor.set_physics_process(false)
    actor.telegraph.emit(center, reach, width, 0.35)
    var paused_warning := encounter.warning as MeshInstance3D
    _check(paused_warning != null and paused_warning.mesh.get_instance_id() == shared_id,
        "Após descartar o nó, reusar mesmo ArrayMesh cacheado para a mesma dimensão")
    game.stats.dead = true
    game.stats.died.emit()
    _check(not _visible_warning(encounter) and _tween_ids() == none and world.contacts.locations.is_empty(),
        "Derrota do jogador enquanto anima a cue libera agendamento e contato imediatamente")
    await process_frame
    _check(not is_instance_valid(paused_warning) and not is_instance_valid(actor),
        "Após a morte não sobrou nó vivo ou cue animada")
    game.stats.dead = false
    if not is_instance_valid(encounter.pedestal) or not _invocar(game, encounter.pedestal.global_position):
        _check(false, "Derrota não impede novo desafio")
        return
    var last: Node3D = encounter.boss
    last.set_physics_process(false)
    last.telegraph.emit(center, reach, width, 0.35)
    var final_warning: Node3D = encounter.warning
    game.player.move(above, true)
    _check(not _visible_warning(encounter) and _tween_ids() == none and world.contacts.locations.is_empty(),
        "Sair da Catedral limpa aviso e agendamento sem esperar o Tween acabar")
    await process_frame
    _check(not is_instance_valid(last) and not is_instance_valid(final_warning) and encounter.get_child_count() == 0
        and _signal_counts(game) == signals and _tween_ids() == none,
        "Saída deixa zero nós, contatos, callbacks adicionais ou animação acumulada")
    print("VITRAL_CUE_DISPOSALS watched_floor=", step, " columns_voxels_readiness=", invalidation,
        " freed_on_edit/death/leave=3")


func _victory_disposal(game: VitralFixture, none: Dictionary) -> void:
    var encounter := game.vitral_encounter
    var world := game.world
    game.player.move(CRYSTAL_FEET, true)
    await process_frame
    if not is_instance_valid(encounter.pedestal) or not _invocar(game, encounter.pedestal.global_position):
        _check(false, "Um encontro limpo pode começar após sair e retornar")
        return
    var actor: Node3D = encounter.boss
    var target := _target(world, encounter.duel_bounds, actor.global_position)
    game.player.move(target)
    for _i in 550:
        if actor.phase == &"exposed":
            break
        await physics_frame
    var warning: Node3D = encounter.warning
    _check(actor.phase == &"exposed" and is_instance_valid(warning)
        and not _visible_warning(encounter) and _tween_ids() == none,
        "Janela nativa exposta sem aviso ou Tween residual")
    actor.hurt(999.0, target)
    _check(not is_instance_valid(game.mobs.encounter_actor) and not _visible_warning(encounter)
        and world.contacts.locations.is_empty(), "Vitória limpa cue, registro de combate e contato no mesmo evento")
    await create_timer(1.8).timeout
    _check(not is_instance_valid(actor) and not is_instance_valid(warning) and _tween_ids() == none
        and game.saves == 1 and game.events == 1,
        "Depois da queda não resta ator, cue ou Tween; a vitória notificou e gravou uma vez")
