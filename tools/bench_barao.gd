extends "res://tools/bench_vitral.gd"
## Controlador e ator reais sobre água de um lago gerado, alvo de QA.
## Sem I/O de saves reais, apresentação gráfica ou medição de FPS.
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/bench_barao.gd
const BARON_ENCOUNTER := "res://scripts/systems/barao_encounter.gd"
const BARON_ACTOR := "res://scripts/entities/barao_boss.gd"
const LAKE_REGION := Vector2i(6, -1)
const LAKE_SHORE := Vector3(824.5, 8.001, -41.5)
const TICKS := 1800
const LIGHT_IDS = preload("res://scripts/core/ids.gd")


class BaronFixture extends VitralFixture:
    var barao_encounter: Node3D
    var saved_meta := ""

    func save_game() -> bool:
        saves += 1
        saved_meta = JSON.stringify(meta)
        return true


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    if not ResourceLoader.exists(BARON_ACTOR) or not ResourceLoader.exists(BARON_ENCOUNTER):
        _check(false, "integrar controlador e ator antes da bancada")
        quit(1)
        return
    _boss_script = load(BARON_ACTOR)
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD.replace("reads += 1", """reads += 1
    if measuring and not read_bounds.has_point(Vector3(x,y,z)):
        outside_reads += 1""") + """
var measuring := false
var outside_reads := 0
var read_bounds := AABB()
"""
    if _world_script.reload() != OK:
        _check(false, "instrumentação de voxels falhou")
        quit(1)
        return
    var game := _wet_fixture({})
    if is_instance_valid(game.barao_encounter):
        node_added.connect(_trace_light)
        await _exercise_baron(game)
        node_added.disconnect(_trace_light)
    game.queue_free()
    await process_frame
    await create_timer(0.15).timeout
    print("BARON_BENCH_SUMMARY failures=", _failures)
    quit(int(_failures != 0))


func _wet_fixture(saved: Dictionary) -> BaronFixture:
    var game := BaronFixture.new()
    root.add_child(game)
    game.meta = saved.duplicate(true)
    game.world = _world_script.new()
    game.player.stats = game.stats
    for node: Node in [game.world, game.player, game.stats, game.mobs]:
        game.add_child(node)
    var world := game.world
    world.set_process(false)
    world.generator = TerrainCounter.new(SEED, 1.0, false, 2, 1)
    world.cave_layout = 2
    world.seed_value = SEED
    world.light_level = 0.75
    world._solid_tbl = preload("res://scripts/voxel/block_database.gd").SOLID
    var center := Network.center(LAKE_REGION.x, LAKE_REGION.y, SEED)
    for x in range((center.x - 21) >> 4, ((center.x + 21) >> 4) + 1):
        for z in range((center.z - 21) >> 4, ((center.z + 21) >> 4) + 1):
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
    var source: Script = load(BARON_ENCOUNTER)
    if source == null or not source.can_instantiate():
        _check(false, "controlador indisponível")
        return game
    game.barao_encounter = source.new()
    game.add_child(game.barao_encounter)
    game.barao_encounter.setup(game)
    return game


func _exercise_baron(game: BaronFixture) -> void:
    var world := game.world
    var system := game.barao_encounter
    var above := LAKE_SHORE + Vector3.UP * 64.0
    game.player.move(above, true)
    await process_frame
    var signals := _signal_counts(game)
    var points := _light_samples(LAKE_SHORE)
    var saved_light := _lighting(world, points)
    var saved_terrain := _terrain_hashes(world)
    var old_water_queue: int = world._water_pending.size()
    var water_spots := 0
    for cell: Vector3i in points:
        water_spots += int(LIGHT_IDS.is_water(world.get_block(cell.x, cell.y, cell.z)))
    _check(points.size() == 42 and water_spots > 0, "amostra usa água real e margem do lago gerado")
    var outside := await _stationary(game)
    _check(outside == Vector3i.ZERO and system.get_child_count() == 0 and _ticking(system) == 0,
        "fora do lago: zero ator, leituras ou processos do duelo")
    var before: Vector3i = world.counters()
    var begin := Time.get_ticks_usec()
    game.player.move(LAKE_SHORE, true)
    var entry_us := Time.get_ticks_usec() - begin
    var entry: Vector3i = world.counters() - before
    await process_frame
    if not is_instance_valid(system.pedestal):
        _check(false, "lago de referência sem altar")
        return
    var altar: Node3D = system.pedestal
    _check(system.get_child_count() == 1 and system.get_child(0) == altar
        and not is_instance_valid(system.boss) and not is_instance_valid(system.warning)
        and _ticking(system) == 0, "nenhum ator/aviso antes da ativação voluntária")
    var altar_idle := await _stationary(game)
    before = world.counters()
    for i in 80:
        game.player.move(LAKE_SHORE + Vector3(float(i & 1), 0.0, 0.0))
    var movement: Vector3i = world.counters() - before
    _check(altar_idle == Vector3i.ZERO and movement == Vector3i.ZERO and system.pedestal == altar,
        "repouso e alternância de células no salão não consultam ou reconstroem")
    if not _activate_baron(game):
        _check(false, "mira real não invocou o Barão")
        return
    var actor: Node3D = system.boss
    _check(_count_actors(system) == 1 and game.mobs.encounter_actor == actor
        and world.contacts.locations.size() == 1, "o altar cria um único ator registrado e um contato")
    var combat := _profile_baron(game, actor)
    if not combat.has("target"):
        return
    var inside: Vector3 = combat.target
    var bounds: AABB = system.duel_bounds
    var pause_at := Vector3(bounds.end.x + 0.18, inside.y, inside.z)
    var hp: float = actor.hp
    var parts := _mesh_ids(actor)
    game.player.move(pause_at)
    var paused := await _stationary(game)
    _check(system.boss == actor and not actor.is_physics_processing()
        and not _wave_visible(system) and paused == Vector3i.ZERO and world.contacts.locations.is_empty(),
        "sair do duelo sem sair do lago cancela onda e deixa o ator dormente")
    game.player.move(inside, true)
    _check(actor.is_physics_processing() and actor.hp == hp and _mesh_ids(actor) == parts,
        "retomar arena reusa ator, vida e malhas")
    game.player.move(above, true)
    _check(not actor.is_physics_processing() and not _wave_visible(system)
        and not is_instance_valid(game.mobs.encounter_actor), "fora do lago desliga faixa e registro imediatamente")
    await process_frame
    _check(not is_instance_valid(actor) and system.get_child_count() == 0 and _signal_counts(game) == signals
        and world.contacts.locations.is_empty(), "saída libera nós/callbacks/contato; sem faixa antiga")

    game.player.move(LAKE_SHORE, true)
    await process_frame
    if not _activate_baron(game):
        _check(false, "reentrada permite novo duelo antes da vitória")
        return
    var interrupted: Node3D = system.boss
    game.player.move(inside)
    interrupted.set_physics_process(false)
    for _i in 240:
        interrupted._physics_process(DT)
        if _wave_visible(system):
            break
    var warned := _wave_visible(system)
    game.stats.dead = true
    game.stats.died.emit()
    await process_frame
    _check(warned and not is_instance_valid(interrupted) and not _wave_visible(system)
        and not is_instance_valid(game.mobs.encounter_actor) and world.contacts.locations.is_empty()
        and _signal_counts(game) == signals, "morte do jogador libera o ator, aviso e contato mesmo durante a preparação")
    game.stats.dead = false
    if not _activate_baron(game):
        _check(false, "novo desafio válido após morte simulada do jogador")
        return
    var defeated: Node3D = system.boss
    game.player.move(inside)
    defeated.set_physics_process(false)
    for _i in 1000:
        defeated._physics_process(DT)
        if defeated.phase == &"exposed":
            defeated.hurt(999.0, inside)
            break
    _check(defeated.hp <= 0.0 and not defeated.is_physics_processing() and not _wave_visible(system)
        and not is_instance_valid(game.mobs.encounter_actor) and world.contacts.locations.is_empty(), "vitória desliga onda e combate sem esperar o cadáver")
    await create_timer(2.0).timeout
    _check(game.saves == 1 and game.events == 1 and not is_instance_valid(defeated)
        and system.get_child_count() == 1 and system.get_child(0) == system.reward_pedestal
        and not is_instance_valid(system.pedestal) and _signal_counts(game) == signals,
        "queda finita deixa só o pedestal do selo; um evento e um save")
    var idle_after := await _stationary(game)
    var after_light := _lighting(world, points)
    var no_edits: bool = world.desired_writes == 0 and world.lighting_writes == 0
    var same_water: bool = world._water_pending.size() == old_water_queue
    var same_terrain := saved_terrain == _terrain_hashes(world) and saved_light == after_light
    var valid := same_terrain and same_water and _light_nodes_created == 0 and no_edits
    _check(valid and idle_after == Vector3i.ZERO, "água/luz inteira/política de spawn intactas; pós-luta sem leituras")

    var reloaded: Variant = JSON.parse_string(game.saved_meta)
    if reloaded is Dictionary:
        var restored := _wet_fixture(reloaded)
        restored.player.move(LAKE_SHORE, true)
        await process_frame
        var quiet := await _stationary(restored)
        var restored_encounter: Node3D = restored.barao_encounter
        _check(quiet == Vector3i.ZERO and restored_encounter.get_child_count() == 1
            and restored_encounter.get_child(0) == restored_encounter.reward_pedestal
            and not is_instance_valid(restored_encounter.pedestal)
            and not is_instance_valid(restored.mobs.encounter_actor),
            "manifesto vencido recria apenas o pedestal de recompensa")
        restored.queue_free()
        await process_frame
    else:
        _check(false, "manifesto de vitória ausente")
    combat.erase("target")
    print("BARON_COMBAT ", JSON.stringify(combat))
    print("BARON_LIFECYCLE entry_us=", entry_us, " entry_columns_voxels_queries=", entry,
        " outside=", outside, " idle_altar=", altar_idle, " inside_moves=", movement, " suspended=", paused,
        " idle_won=", idle_after, " light_samples=", points.size(), " wet_samples=", water_spots,
        " water_light_unchanged=", valid, " light_nodes=", _light_nodes_created)


func _profile_baron(game: BaronFixture, actor: Node3D) -> Dictionary:
    var system := game.barao_encounter
    var world := game.world
    var bounds: AABB = system.duel_bounds
    var lane: Dictionary = system.arena
    var start: Vector3 = lane.wave_from
    var end: Vector3 = lane.wave_to
    var axis := start.direction_to(end)
    var length := start.distance_to(end)
    var target := start.lerp(end, 0.63) - Vector3.UP * 0.30
    var side := Vector3(axis.z, 0.0, -axis.x)
    var evasion := target + side * 1.2
    _check(bounds.has_point(target) and bounds.has_point(evasion)
        and _wet_under(world, target) and _wet_under(world, evasion),
        "a linha de ataque e a esquiva lateral permanecem dentro da água da mesma arena")
    game.player.move(target)
    actor.set_physics_process(false)
    var monitor := {"warns": 0, "clear": 0, "crests": 0, "bad_geometry": 0,
        "width": 0.0, "depth": 0.0, "progress": -1.0, "last_global": Vector3.INF, "dodged": 0,
        "hit_regions": 0, "bad_hits": 0, "warning_span": 0.0}
    var warnings := {}
    var meshes := _mesh_ids(actor)
    var windup_parts := {}
    var crest_parts := {}
    var cycles := 0
    var hits_per_wave: Array[int] = []
    actor.telegraph.connect(func(origin: Vector3, direction: Vector3, reach: float, half: float,
            _duration: float) -> void:
        monitor.warns += 1
        monitor.width = half
        monitor.progress = -1.0
        monitor.last_global = Vector3.INF
        var padding := (start - origin).dot(axis)
        monitor.depth = padding
        monitor.warning_span = reach
        var has_axis := absf((start - origin).dot(side)) <= 0.02 and direction.dot(axis) >= 0.99
        var has_span := padding > 0.12 and padding <= 0.50 and absf(length + 2.0 * padding - reach) <= 0.02
        if not has_axis or not has_span or half <= 0.0 or not _matches_visual(system, origin, direction, half, reach, false):
            monitor.bad_geometry += 1
        if is_instance_valid(system.warning):
            warnings[system.warning.get_instance_id()] = true
            windup_parts[system.warning.mesh.get_instance_id()] = true)
    actor.crest_advanced.connect(func(center: Vector3, direction: Vector3, half: float,
            depth: float, progress: float) -> void:
        monitor.crests += 1
        var offset := center - start
        var pos := offset.dot(axis)
        var along := direction.dot(axis) >= 0.99 and absf(offset.dot(side)) <= 0.08
        var spans := absf(half - monitor.width) <= 0.02 and absf(depth - monitor.depth) <= 0.02
        var advances: bool = progress >= monitor.progress and absf(pos - progress * length) <= 0.03
        if not along or not spans or not advances or not _matches_visual(system, center, direction, half, depth, true):
            monitor.bad_geometry += 1
        monitor.progress = progress
        monitor.last_global = center
        if is_instance_valid(system.warning):
            crest_parts[system.warning.mesh.get_instance_id()] = true)
    actor.cleared.connect(func() -> void: monitor.clear += 1)
    var elapsed: Array[int] = []
    var wave_elapsed: Array[int] = []
    var reads: Array[int] = []
    var wave_reads: Array[int] = []
    var phases := {}
    var attack_delta := 0
    var hp_changed := false
    var shielded := false
    world.read_bounds = bounds.grow(3.0)
    world.measuring = true
    var before: Vector3i = world.counters()
    for i in TICKS:
        var voxels_before: int = world.reads
        var old_phase: StringName = actor.phase
        var old_hits := game.player.hits
        var then := Time.get_ticks_usec()
        actor._physics_process(DT)
        var call_us := Time.get_ticks_usec() - then
        elapsed.append(call_us)
        if old_phase == &"wave" or actor.phase == &"wave":
            wave_elapsed.append(call_us)
            wave_reads.append(world.reads - voxels_before)
        reads.append(world.reads - voxels_before)
        phases[actor.phase] = int(phases.get(actor.phase, 0)) + 1
        if game.player.hits > old_hits:
            attack_delta += game.player.hits - old_hits
            monitor.hit_regions += 1
            var hit_offset: Vector3 = game.player.global_position - monitor.last_global
            if absf(hit_offset.dot(side)) > monitor.width or absf(hit_offset.dot(axis)) > monitor.depth + 0.10:
                monitor.bad_hits += 1
        if old_phase != &"wave" and actor.phase == &"wave" and cycles % 2 == 1:
            game.player.global_position = evasion
            monitor.dodged += 1
        if old_phase == &"wave" and actor.phase != &"wave":
            hits_per_wave.append(attack_delta)
            cycles += 1
            attack_delta = 0
            game.player.global_position = target
        if actor.phase == &"windup" and not shielded:
            var guarded: float = actor.hp
            actor.hurt(1.0, target)
            shielded = actor.hp == guarded
        if actor.phase == &"exposed" and not hp_changed:
            var hp: float = actor.hp
            actor.hurt(1.0, target)
            hp_changed = actor.hp < hp and actor.hp > 0.0
    world.measuring = false
    var counts: Vector3i = world.counters() - before
    var alternates := hits_per_wave.size() >= 4
    for i in hits_per_wave.size():
        alternates = alternates and hits_per_wave[i] == int(i % 2 == 0)
    _check(alternates and monitor.dodged >= 2 and monitor.hit_regions >= 2 and hp_changed and shielded,
        "a faixa atinge uma vez no centro; mover para o lado após começar evadiu cada outra onda")
    _check(monitor.bad_geometry == 0 and monitor.bad_hits == 0 and monitor.crests > 0 and monitor.warns >= 4
        and warnings.size() == 1 and windup_parts.size() == 1 and crest_parts.size() == 1
        and windup_parts != crest_parts and meshes == _mesh_ids(actor),
        "crista segue o mesmo eixo/largura do aviso, com malhas reutilizadas")
    _check(counts.x == 0 and world.outside_reads == 0 and reads.max() <= 8 and wave_reads.max() <= 3,
        "luta não varre colunas/mundo; leituras limitadas ao entorno")
    return {
        "target": target, "ticks": TICKS, "tick_p50_p95_us": _percentiles(elapsed),
        "wave_ticks": wave_elapsed.size(), "wave_p50_p95_us": _percentiles(wave_elapsed) if not wave_elapsed.is_empty() else [],
        "reads_p50_p95": _percentiles(reads), "max_reads_per_tick": reads.max(), "max_reads_wave": wave_reads.max(),
        "total_voxel_reads": counts.y,
        "columns": counts.x, "chunks_checked": counts.z, "outside_reads": world.outside_reads,
        "phases": phases, "events": monitor, "hits_per_wave": hits_per_wave,
        "warning_nodes": warnings.size(), "warning_mesh_resources": windup_parts.size() + crest_parts.size(),
        "stable_actor_mesh_nodes": meshes.size(),
    }


func _activate_baron(game: BaronFixture) -> bool:
    var system := game.barao_encounter
    if not is_instance_valid(system.pedestal):
        return false
    var focus: Vector3 = system.pedestal.global_position
    var feet := focus + Vector3(-0.8, 0.01, 0.0)
    game.player.move(feet)
    var eye := feet + Vector3.UP * 1.62
    var direction := eye.direction_to(focus + Vector3.UP * 0.23)
    var target: Dictionary = game.world.raycast(eye, direction, 3.0)
    return system.use_in_view(eye, direction, 3.0, target) and is_instance_valid(system.boss)


func _wave_visible(system: Node3D) -> bool:
    return is_instance_valid(system.warning) and system.warning.is_visible_in_tree()


func _matches_visual(system: Node3D, at: Vector3, axis: Vector3, width: float,
        depth: float, crest: bool) -> bool:
    if not _wave_visible(system) or not system.warning is MeshInstance3D or system.warning.mesh == null:
        return false
    var visual: MeshInstance3D = system.warning
    var pose := visual.global_transform
    var bounds := visual.get_aabb()
    var at_delta := pose.origin - at
    return absf(pose.basis.x.length() - width) < 0.02 and absf(pose.basis.z.length() - depth) < 0.02 \
        and pose.basis.z.normalized().dot(axis) > 0.99 and absf(at_delta.y) < 0.10 \
        and Vector2(at_delta.x, at_delta.z).length() < 0.02 \
        and absf(bounds.position.x + 1.0) < 0.01 and absf(bounds.end.x - 1.0) < 0.01 \
        and absf(bounds.position.z - (-1.0 if crest else 0.0)) < 0.01 and absf(bounds.end.z - 1.0) < 0.01


func _light_samples(feet: Vector3) -> Array[Vector3i]:
    var sample: Array[Vector3i] = [Vector3i(feet.floor()), Vector3i(824, 127, -46)]
    for z in range(-50, -42):
        for x in range(821, 826):
            sample.append(Vector3i(x, 7, z))
    return sample


func _wet_under(world: Node, feet: Vector3) -> bool:
    var cell := Vector3i(feet.floor())
    return LIGHT_IDS.is_water(world.get_block(cell.x, cell.y, cell.z))
