extends "res://tools/bench_barao.gd"
## A Ferruginosa natural contém o controlador real e um alvo de QA.
## Não usa saves reais, apresentação gráfica, GPU ou medição de FPS.
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/bench_ferrum.gd
const FERRUM_PATH := "res://scripts/systems/ferrum_encounter.gd"
const ACTOR_PATH := "res://scripts/entities/ferrum_boss.gd"
const FERRUM_STEPS := 1950


class FerrumFixture extends BaronFixture:
    var ferrum_encounter: Node3D


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    if not ResourceLoader.exists(ACTOR_PATH) or not ResourceLoader.exists(FERRUM_PATH):
        _check(false, "integrar Ferrúm antes de executar a bancada")
        quit(1)
        return
    _boss_script = load(ACTOR_PATH)
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD.replace("reads += 1", """reads += 1
    if measuring and not read_bounds.has_point(Vector3(x,y,z)):
        outside_reads += 1""") + """
var measuring := false
var outside_reads := 0
var read_bounds := AABB()
"""
    if _world_script.reload() != OK:
        _check(false, "instrumentação do VoxelWorld indisponível")
        quit(1)
        return
    var game := _iron_fixture({})
    if is_instance_valid(game.ferrum_encounter):
        node_added.connect(_trace_light)
        await _exercise_ferrum(game)
        node_added.disconnect(_trace_light)
    game.queue_free()
    await process_frame
    await create_timer(0.15).timeout
    print("FERRUM_BENCH_SUMMARY failures=", _failures)
    quit(int(_failures != 0))


func _iron_fixture(saved: Dictionary) -> FerrumFixture:
    var game := FerrumFixture.new()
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
    var center := Network.center(RUST.x, RUST.y, SEED)
    for x in range((center.x - 24) >> 4, ((center.x + 24) >> 4) + 1):
        for z in range((center.z - 24) >> 4, ((center.z + 24) >> 4) + 1):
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
    var source: Script = load(FERRUM_PATH)
    if source == null or not source.can_instantiate():
        _check(false, "controlador não pôde ser instanciado")
        return game
    game.ferrum_encounter = source.new()
    game.add_child(game.ferrum_encounter)
    game.ferrum_encounter.setup(game)
    return game


func _exercise_ferrum(game: FerrumFixture) -> void:
    var world := game.world
    var system := game.ferrum_encounter
    var above := RUST_FEET + Vector3.UP * 64.0
    game.player.move(above, true)
    await process_frame
    var signal_count := _signal_counts(game)
    var samples := _ferrum_light_points()
    var old_light := _lighting(world, samples)
    var old_terrain := _terrain_hashes(world)
    var outside := await _stationary(game)
    _check(outside == Vector3i.ZERO and system.get_child_count() == 0 and _ticking(system) == 0,
        "fora da Ferruginosa: nem apresentação, nem consultas, nem ticks")
    var prior: Vector3i = world.counters()
    var begin := Time.get_ticks_usec()
    game.player.move(RUST_FEET, true)
    var entry_us := Time.get_ticks_usec() - begin
    var entry: Vector3i = world.counters() - prior
    await process_frame
    if not is_instance_valid(system.pedestal):
        _check(false, "Ferruginosa natural (-2,4) sem altar na fixture")
        return
    var focus: Node3D = system.pedestal
    _check(system.get_child_count() == 1 and system.get_child(0) == focus and _ticking(system) == 0
        and not is_instance_valid(system.boss) and not is_instance_valid(system.warning),
        "explorar cria só o altar, nenhum ator/aviso/tick")
    var altar_idle := await _stationary(game)
    prior = world.counters()
    for i in 80:
        game.player.move(RUST_FEET + Vector3(float(i & 1), 0.0, 0.0))
    var local_move: Vector3i = world.counters() - prior
    _check(altar_idle == Vector3i.ZERO and local_move == Vector3i.ZERO and system.pedestal == focus,
        "parado no altar ou movendo entre células do salão não consulta nem recria palco")
    if not _activate_ferrum(game):
        _check(false, "uso pela mira não invocou Ferrúm")
        return
    var actor: Node3D = system.boss
    _check(_count_actors(system) == 1 and game.mobs.encounter_actor == actor
        and world.contacts.locations.size() == 1, "uma interação instala um único ator e contato")
    var combat := _profile_ferrum(game, actor)
    if not combat.has("safe"):
        return
    var safe: Vector3 = combat.safe
    var bounds: AABB = system.duel_bounds
    var actor_meshes := _mesh_ids(actor)
    var actor_hp: float = actor.hp
    var beside := Vector3(bounds.end.x + 0.15, safe.y, safe.z)
    game.player.move(beside)
    var pause_reads := await _stationary(game)
    _check(system.boss == actor and not actor.is_physics_processing() and not _overlay_visible(system)
        and pause_reads == Vector3i.ZERO and world.contacts.locations.is_empty(),
        "sair da arena suspende o ator, apaga faixas e deixa de consultar mundo")
    game.player.move(safe, true)
    _check(system.boss == actor and actor.is_physics_processing() and actor.hp == actor_hp
        and _mesh_ids(actor) == actor_meshes, "reentrada no duelo não repõe vida ou recria o ator")
    game.player.move(above, true)
    await process_frame
    _check(not is_instance_valid(actor) and system.get_child_count() == 0 and world.contacts.locations.is_empty()
        and _signal_counts(game) == signal_count, "sair da Ferruginosa retira avisos/ator/contatos sem acumular sinais")
    game.player.move(RUST_FEET, true)
    await process_frame
    if not _activate_ferrum(game):
        _check(false, "desafio interrompido pode ser tentado novamente")
        return

    var interrupted: Node3D = system.boss
    game.player.move(safe)
    interrupted.set_physics_process(false)
    for _i in 240:
        interrupted._physics_process(DT)
        if _overlay_visible(system):
            break
    var warned := _overlay_visible(system)
    game.stats.dead = true
    game.stats.died.emit()
    await process_frame
    _check(warned and not is_instance_valid(interrupted) and not _overlay_visible(system)
        and not is_instance_valid(game.mobs.encounter_actor) and world.contacts.locations.is_empty()
        and _signal_counts(game) == signal_count, "morte do jogador no aviso limpa ator, faixas e contatos")
    game.stats.dead = false
    if not _activate_ferrum(game):
        _check(false, "novo desafio disponível depois de morte simulada do jogador")
        return
    var defeated: Node3D = system.boss
    game.player.move(safe)
    defeated.set_physics_process(false)
    for _i in 1000:
        defeated._physics_process(DT)
        if defeated.phase == &"exposed":
            defeated.hurt(999.0, safe)
            break
    _check(defeated.hp <= 0.0 and not defeated.is_physics_processing() and not _overlay_visible(system)
        and not is_instance_valid(game.mobs.encounter_actor) and world.contacts.locations.is_empty(),
        "vitória solta o registro e apaga ataque imediatamente")
    await create_timer(2.0).timeout
    _check(game.saves == 1 and game.events == 1 and not is_instance_valid(defeated)
        and system.get_child_count() == 1 and system.get_child(0) == system.reward_pedestal
        and not is_instance_valid(system.pedestal) and _signal_counts(game) == signal_count,
        "queda finita deixa só o pedestal de recompensa; um evento e uma gravação")
    var won_idle := await _stationary(game)
    var reads_unchanged := old_light == _lighting(world, samples)
    var terrain_unchanged := old_terrain == _terrain_hashes(world)
    var quiet_world: bool = world.lighting_writes == 0 and world.desired_writes == 0
    _check(samples.size() == 42 and reads_unchanged and terrain_unchanged and quiet_world
        and _light_nodes_created == 0 and won_idle == Vector3i.ZERO,
        "42 pontos de luz/hostis e voxels intactos, sem emissor novo ou leituras pós-vitória")
    var decoded: Variant = JSON.parse_string(game.saved_meta)
    if decoded is Dictionary:
        var reopened := _iron_fixture(decoded)
        reopened.player.move(RUST_FEET, true)
        await process_frame
        var reopened_idle := await _stationary(reopened)
        var restored_encounter: Node3D = reopened.ferrum_encounter
        _check(reopened_idle == Vector3i.ZERO and restored_encounter.get_child_count() == 1
            and restored_encounter.get_child(0) == restored_encounter.reward_pedestal
            and not is_instance_valid(restored_encounter.pedestal)
            and not is_instance_valid(reopened.mobs.encounter_actor),
            "manifesto vencido recria apenas o pedestal de recompensa")
        reopened.queue_free()
        await process_frame
    else:
        _check(false, "manifesto da vitória precisa existir")
    combat.erase("safe")
    print("FERRUM_COMBAT ", JSON.stringify(combat))
    print("FERRUM_LIFECYCLE entry_us=", entry_us, " entry_columns_voxels_queries=", entry,
        " outside=", outside, " idle_altar=", altar_idle, " local_moves=", local_move,
        " suspended=", pause_reads, " idle_won=", won_idle, " integer_light_samples=", samples.size(),
        " same_light=", reads_unchanged, " same_voxels=", terrain_unchanged, " light_3d=", _light_nodes_created)


func _profile_ferrum(game: FerrumFixture, actor: Node3D) -> Dictionary:
    var system := game.ferrum_encounter
    var world := game.world
    var arena: Dictionary = system.arena
    var safe_cells := _certified_safe_cells(world, arena)
    if safe_cells.size() < 2:
        _check(false, "as duas posições oficiais precisam de piso seco fora dos três discos")
        return {}
    var safe: Vector3 = safe_cells[0]
    game.player.move(safe)
    actor.set_physics_process(false)
    var counts := {"tick": 0, "created": 0, "clear": 0, "sequence_errors": 0,
        "bad_hits": 0, "visual_errors": 0, "checked_impacts": 0, "off_impact_reads": 0}
    var schedule := {"points": PackedVector3Array(), "radius": 0.0, "duration": 0.0, "spacing": 0.0,
        "announced_at": 0, "index": 0, "mesh": -1, "last_impact": Vector3.INF}
    var warnings := {}
    var checked_meshes := {}
    var actor_nodes := _mesh_ids(actor)
    var per_sequence: Array[int] = []
    var hits_by_sequence: Array[int] = []
    var attack_count := 0
    var new_sequence := 0
    var seen_count := 0
    actor.telegraph.connect(func(points: PackedVector3Array, radius: float, duration: float, spacing: float) -> void:
        counts.created += 1
        schedule.points = points.duplicate()
        schedule.radius = radius
        schedule.duration = duration
        schedule.spacing = spacing
        schedule.announced_at = counts.tick
        schedule.index = 0
        schedule.last_impact = Vector3.INF
        if points.size() != 3 or radius <= 0.0 or duration <= 0.0 or spacing <= 0.0:
            counts.sequence_errors += 1
        if not _overlay_visible(system) or not system.warning is MeshInstance3D or system.warning.mesh == null:
            counts.visual_errors += 1
        else:
            var visual: MeshInstance3D = system.warning
            warnings[visual.get_instance_id()] = true
            schedule.mesh = visual.mesh.get_instance_id()
            if not checked_meshes.has(schedule.mesh):
                checked_meshes[schedule.mesh] = true
                if not _warning_discs_match(visual, points, radius):
                    counts.visual_errors += 1)
    actor.impact_at.connect(func(index: int, point: Vector3, radius: float) -> void:
        counts.checked_impacts += 1
        var nth: int = schedule.index
        var distance_in_ticks: int = counts.tick - schedule.announced_at
        var expected_seconds: float = schedule.duration + float(nth) * schedule.spacing
        if (index != nth or index < 0 or index >= schedule.points.size()
                or absf(radius - schedule.radius) > 0.001
                or absf(distance_in_ticks * DT - expected_seconds) > 0.07):
            counts.sequence_errors += 1
        elif not point.is_equal_approx(schedule.points[index]):
            counts.sequence_errors += 1
        schedule.index += 1
        schedule.last_impact = point
        if not _overlay_visible(system) or system.warning.mesh.get_instance_id() != schedule.mesh \
                or not system.warning.material_override is ShaderMaterial \
                or system.warning.material_override.get_shader_parameter("impact_index") != index:
            counts.visual_errors += 1)
    actor.cleared.connect(func() -> void: counts.clear += 1)
    var times: Array[int] = []
    var pulse_times: Array[int] = []
    var reads: Array[int] = []
    var phases := {}
    var unguarded := false
    var deflected := false
    var bounds: AABB = arena.bounds
    world.read_bounds = bounds.grow(3.0)
    world.measuring = true
    var before: Vector3i = world.counters()
    for i in FERRUM_STEPS:
        counts.tick = i
        var old_reads: int = world.reads
        var last: StringName = actor.phase
        var old_hits := game.player.hits
        var old_impacts: int = counts.checked_impacts
        var t := Time.get_ticks_usec()
        actor._physics_process(DT)
        var us := Time.get_ticks_usec() - t
        times.append(us)
        var frame_reads: int = world.reads - old_reads
        reads.append(frame_reads)
        if last == &"pulse" and actor.phase == &"pulse" and counts.checked_impacts == old_impacts and frame_reads > 0:
            counts.off_impact_reads += 1
        if actor.phase == &"pulse" or last == &"pulse":
            pulse_times.append(us)
        phases[actor.phase] = int(phases.get(actor.phase, 0)) + 1
        if game.player.hits > old_hits:
            var pos := game.player.global_position
            var hit: Vector3 = schedule.last_impact
            if not hit.is_finite() or Vector2(pos.x - hit.x, pos.z - hit.z).length() > schedule.radius + 0.001:
                counts.bad_hits += 1
            attack_count += game.player.hits - old_hits
        if counts.created > new_sequence:
            new_sequence = counts.created
            seen_count = 0
            attack_count = 0
            if schedule.points.size() > 0 and new_sequence % 2 == 1:
                game.player.global_position = schedule.points[0] + Vector3.UP * 0.001
            else:
                var refuge := floori(new_sequence / 2.0) % safe_cells.size()
                game.player.global_position = safe_cells[refuge]
        if schedule.index > seen_count:
            seen_count = schedule.index
            if new_sequence % 2 == 1 and seen_count < schedule.points.size():
                game.player.global_position = schedule.points[seen_count] + Vector3.UP * 0.001
        if last == &"pulse" and actor.phase == &"exposed":
            per_sequence.append(schedule.index)
            hits_by_sequence.append(attack_count)
            game.player.global_position = safe
        if actor.phase == &"windup" and not deflected:
            var hp: float = actor.hp
            actor.hurt(1.0, game.player.global_position)
            deflected = actor.hp == hp
        if actor.phase == &"exposed" and not unguarded:
            var hp: float = actor.hp
            actor.hurt(1.0, safe)
            unguarded = actor.hp < hp and actor.hp > 0.0
    world.measuring = false
    var deltas: Vector3i = world.counters() - before
    var sequence_valid := per_sequence.size() >= 4 and hits_by_sequence.size() == per_sequence.size()
    for i in per_sequence.size():
        sequence_valid = sequence_valid and per_sequence[i] == 3 and hits_by_sequence[i] == (3 if i % 2 == 0 else 0)
    _check(sequence_valid and counts.sequence_errors == 0 and counts.bad_hits == 0 and unguarded and deflected,
        "sequência travada 0→1→2, três acertos dirigidos alternam com zero impactos na faixa segura")
    _check(counts.created >= 4 and counts.visual_errors == 0 and warnings.size() == 1
        and _mesh_ids(actor) == actor_nodes, "um aviso visível reutilizado e mesmas malhas do ator")
    _check(deltas.x == 0 and deltas.z == 0 and world.outside_reads == 0
        and counts.off_impact_reads == 0 and reads.max() <= 72,
        "consultas só ao redor do palco, nenhuma varredura de colunas/chunks")
    return {
        "safe": safe, "certified_safe_cells": safe_cells, "ticks": FERRUM_STEPS, "tick_p50_p95_us": _percentiles(times),
        "pulse_p50_p95_us": _percentiles(pulse_times) if not pulse_times.is_empty() else [],
        "pulse_ticks": pulse_times.size(), "reads_p50_p95": _percentiles(reads),
        "total_voxel_reads": deltas.y, "maximum_reads": reads.max(), "columns": deltas.x,
        "chunks_checked": deltas.z, "outside_reads": world.outside_reads, "phases": phases,
        "warning_nodes": warnings.size(), "warning_meshes_at_telegraph": checked_meshes.size(),
        "actor_meshes": actor_nodes.size(),
        "per_sequence": per_sequence, "hits_by_sequence": hits_by_sequence, "events": counts.duplicate(),
    }


func _activate_ferrum(game: FerrumFixture) -> bool:
    var system := game.ferrum_encounter
    if not is_instance_valid(system.pedestal):
        return false
    var at: Vector3 = system.pedestal.global_position
    for offset: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
        var feet := at + offset + Vector3.UP * 0.001
        if not system.duel_bounds.has_point(feet) or not _floor_clear(game.world, feet):
            continue
        game.player.move(feet)
        var eye := feet + Vector3.UP * 1.62
        var direction := eye.direction_to(at + Vector3.UP * 0.22)
        var ray: Dictionary = game.world.raycast(eye, direction, 3.0)
        if system.use_in_view(eye, direction, 3.0, ray) and is_instance_valid(system.boss):
            return true
    return false


func _certified_safe_cells(world: Node, arena: Dictionary) -> Array[Vector3]:
    var bounds: AABB = arena.bounds
    var pads: Variant = arena.strikes
    var margin: float = float(arena.radius) + 0.08
    var valid: Array[Vector3] = []
    for authored: Vector3 in arena.get("attack_positions", []):
        var at := authored + Vector3.UP * 0.001
        var separate := true
        for pad: Vector3 in pads:
            if Vector2(at.x - pad.x, at.z - pad.z).length_squared() <= margin * margin:
                separate = false
                break
        if separate and bounds.has_point(at) and _floor_clear(world, at):
            valid.append(at)
    return valid


func _floor_clear(world: Node, feet: Vector3) -> bool:
    var cell := Vector3i(feet.floor())
    var floor_id: int = world.get_block(cell.x, cell.y - 1, cell.z)
    var solid := preload("res://scripts/voxel/block_database.gd").is_solid_block(floor_id)
    return solid and world.get_block(cell.x, cell.y, cell.z) == 0 and world.get_block(cell.x, cell.y + 1, cell.z) == 0


func _overlay_visible(system: Node3D) -> bool:
    return is_instance_valid(system.warning) and system.warning.is_visible_in_tree()


func _warning_discs_match(visual: MeshInstance3D, declared: PackedVector3Array, radius: float) -> bool:
    if visual.mesh.get_surface_count() != 1 or declared.size() != 3:
        return false
    var arrays := visual.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var ids: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    if vertices.is_empty() or vertices.size() != ids.size():
        return false
    var outer := [0.0, 0.0, 0.0]
    for i in vertices.size():
        var tag := int(ids[i].x)
        if tag < 0 or tag >= 3:
            return false
        var p := visual.global_transform * vertices[i] - declared[tag]
        var r := Vector2(p.x, p.z).length()
        if r > radius + 0.005:
            return false
        outer[tag] = maxf(outer[tag], r)
    for observed: float in outer:
        if absf(observed - radius) > 0.005:
            return false
    return true


func _ferrum_light_points() -> Array[Vector3i]:
    var samples: Array[Vector3i] = [Vector3i(RUST_FEET.floor()), Vector3i(-197, 127, 574)]
    for z in range(569, 577):
        for x in range(-200, -195):
            samples.append(Vector3i(x, 10, z))
    return samples
