extends "res://tools/bench_odran_gate.gd"
## Duelo do Odran sobre Jardim natural, controlador/ator/recursos reais.
## Requer perfil XDG descartável sob /tmp; nunca acessar perfis reais.
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/bench_odran.gd
## Tempos de CPU do tick isolado, não FPS/GPU/HD/Windows.
const ODRAN_ENCOUNTER := "res://scripts/systems/odran_encounter.gd"
const ODRAN_ACTOR := "res://scripts/entities/odran_boss.gd"
const COMBAT_TICKS := 2700
const COMBAT_DT := 1.0 / 60.0
var _actor_script: Script


class DuelTarget extends PlayerFixture:
    var stats: StatsFixture
    var creative := false
    var spectator := false
    var hits := 0
    var damage := 0.0

    func take_damage(amount: float, _position: Vector3, _impulse: float) -> void:
        hits += 1
        damage += amount


class DuelFixture extends OdranFixture:
    var odran_encounter: Node3D
    var events := 0

    func count_event(_name: String) -> void:
        events += 1


func _run() -> void:
    var path := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not path.begins_with("/tmp/") or not user.begins_with(path.trim_suffix("/") + "/"):
        push_error("Use um XDG_DATA_HOME descartável sob /tmp")
        quit(1)
        return
    if not ResourceLoader.exists(ODRAN_ENCOUNTER) or not ResourceLoader.exists(ODRAN_ACTOR):
        push_error("Integre controlador e ator antes de iniciar a bancada")
        quit(1)
        return
    root.get_node("Sfx").stop_playback()
    _actor_script = load(ODRAN_ACTOR)
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD.replace("reads += 1", """reads += 1
    if measuring and not read_bounds.has_point(Vector3(x, y, z)):
        outside_reads += 1""") + """
var measuring := false
var outside_reads := 0
var read_bounds := AABB()
var rays := 0

func raycast(origin: Vector3, dir: Vector3, max_dist: float,
        combat: bool = false, collect_source: bool = false) -> Dictionary:
    if measuring:
        rays += 1
    return super.raycast(origin, dir, max_dist, combat, collect_source)
"""
    if _world_script.reload() != OK:
        quit(1)
        return
    root.get_node("Sfx").stop_playback()
    node_added.connect(_trace_garden)
    var game := _duel_fixture()
    if is_instance_valid(game.odran_encounter):
        await _exercise_odran(game)
    if not game.world_id.is_empty():
        game.save_manager.delete_world(game.world_id)
    game.queue_free()
    await process_frame
    node_added.disconnect(_trace_garden)
    _check(_light_nodes_created == 0 and _effects == 0,
        "Nenhuma luz, partícula ou Timer durante todo o roteiro")
    print("ODRAN_BENCH_SUMMARY lights=", _light_nodes_created, " effects=", _effects, " failures=", _failures)
    quit(int(_failures != 0))


func _duel_fixture(id: String = "") -> DuelFixture:
    var game := DuelFixture.new()
    root.add_child(game)
    game.save_manager = root.get_node("SaveManager")
    game.world_id = id
    if game.world_id.is_empty():
        game.world_id = game.save_manager.create_world("QA Odran final", SEED, Ids.MODE_SURVIVAL, 2, 4)
    if game.world_id.is_empty():
        _check(false, "Manifesto descartável inicial")
        return game
    game.meta = game.save_manager.load_meta(game.world_id)
    game.inventory.deserialize(game.meta.get("player", {}).get("inventory", []))
    game.world = _world_script.new()
    game.player.free()
    game.player = DuelTarget.new()
    game.player.stats = game.stats
    for node: Node in [game.world, game.player, game.stats, game.mobs]:
        game.add_child(node)
    var world := game.world
    world.set_process(false)
    world.seed_value = SEED
    world.cave_layout = 2
    world.generator = TerrainCounter.new(SEED, 1.0, false, 2, int(game.meta.get("silent_lakes_layout", 0)))
    world.light_level = 0.75
    world._solid_tbl = preload("res://scripts/voxel/block_database.gd").SOLID
    var center := Network.center(GARDEN.x, GARDEN.y, SEED)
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
    game.odran_ritual = load(ODRAN_SYSTEM).new()
    game.add_child(game.odran_ritual)
    game.odran_ritual.setup(game)
    var source: Script = load(ODRAN_ENCOUNTER)
    if source == null or not source.can_instantiate():
        _check(false, "Controlador final compila")
        return game
    game.odran_encounter = source.new()
    game.add_child(game.odran_encounter)
    game.odran_encounter.setup(game)
    return game


func _exercise_odran(game: DuelFixture) -> void:
    var world := game.world
    var system := game.odran_encounter
    var ritual := game.odran_ritual
    var above := GARDEN_FEET + Vector3.UP * 64.0
    _apply_seals(game, LEGACY_MASK, true)
    _apply_seals(game, ALL_BITS, false)
    var bag := game.inventory.serialize()
    game.player.move(above, true)
    await process_frame
    var disk_chunks := _snapshot_garden_chunks(game)
    var points := _light_in_garden(game.root_grotto.plan, GARDEN_FEET)
    var light := _lighting(world, points)
    var voxels := _terrain_hashes(world)
    var quiet_out := await _idle(game)
    var signals := _profile_flags(game)
    _check(quiet_out == Vector3i.ZERO and system.get_child_count() == 0,
        "Fora do Jardim não instala altar/ator nem lê blocos")
    game.player.move(GARDEN_FEET, true)
    await process_frame
    if not is_instance_valid(ritual.pedestal):
        _check(false, "Jardim real sem altar do ritual")
        return
    var ritual_ray := _garden_ray(world, ritual)
    ritual.use_in_view(ritual_ray.eye, ritual_ray.direction, 4.0, ritual_ray.target)
    _check(not ritual.armed and not is_instance_valid(system.pedestal) and not is_instance_valid(system.boss)
        and not is_instance_valid(system.restoration) and game.save_attempts == 0,
        "Cinco registros + seis itens reais não armam nem criam desafio")
    _apply_seals(game, ALL_BITS, true)
    var unarmed_idle := await _idle(game)
    _check(unarmed_idle == Vector3i.ZERO and not ritual.armed and not is_instance_valid(system.pedestal)
        and not is_instance_valid(system.boss), "Seis comprovantes sem interação com o ritual não criam desafio")

    var original_garden := _snapshot(game.root_grotto)
    var before: Vector3i = world.counters()
    var begin := Time.get_ticks_usec()
    ritual.use_in_view(ritual_ray.eye, ritual_ray.direction, 4.0, ritual_ray.target)
    var armed_us := Time.get_ticks_usec() - begin
    var armed_reads: Vector3i = world.counters() - before
    await process_frame
    if not is_instance_valid(system.pedestal):
        _check(false, "Após armamento, o Jardim real precisa de um único altar do duelo")
        return
    var pedestal: Node3D = system.pedestal
    _check(ritual.armed and game.save_attempts == 1 and not is_instance_valid(system.boss)
        and not is_instance_valid(system.warning) and system.get_child_count() == 1,
        "Ritual armado grava uma vez e só prepara o altar, sem invocação automática")
    var altar_idle := await _idle(game)
    before = world.counters()
    for i in 80:
        game.player.move(GARDEN_FEET + GARDEN_STEP * float(i & 1))
    var movement: Vector3i = world.counters() - before
    _check(altar_idle == Vector3i.ZERO and movement == Vector3i.ZERO and system.pedestal == pedestal,
        "Estacionado ou atravessando células do Jardim não refaz altar/suportes")
    if not _challenge_odran(game):
        _check(false, "Mira real não invocou o Odran")
        return
    var actor: Node3D = system.boss
    _check(actor.get_script() == _actor_script and game.mobs.encounter_actor == actor
        and not is_instance_valid(system.warning) and world.contacts.locations.size() == 1,
        "Uma ativação instala só um Odran, um contato e nenhum aviso antes da preparação")
    var combat := _profile_odran(game, actor)
    if not combat.has("safe"):
        return
    var safe: Vector3 = combat.safe
    var bounds: AABB = system.duel_bounds
    var hp: float = actor.hp
    var actor_mesh_ids := _odran_meshes(actor)
    var beside := _duel_outside(bounds, safe)
    game.player.move(beside)
    var pause_reads := await _idle(game)
    _check(system.boss == actor and not actor.is_physics_processing() and not _crown_visible(system)
        and pause_reads == Vector3i.ZERO and world.contacts.locations.is_empty(),
        "Sair da arena dentro do Jardim suspende, limpa coroa/contato e não consulta por quadro")
    game.player.move(safe, true)
    _check(system.boss == actor and actor.is_physics_processing() and actor.hp == hp
        and _odran_meshes(actor) == actor_mesh_ids, "Retomar preserva o mesmo ator, HP e malhas")
    game.player.move(above, true)
    await process_frame
    _check(not is_instance_valid(actor) and system.get_child_count() == 0
        and not is_instance_valid(game.mobs.encounter_actor) and world.contacts.locations.is_empty()
        and signals == _profile_flags(game), "Sair do Jardim descarta a luta e não acumula callbacks")
    game.player.move(GARDEN_FEET, true)
    await process_frame
    if not _challenge_odran(game):
        _check(false, "O Jardim reaberto volta a oferecer o duelo antes da vitória")
        return
    var interrupted: Node3D = system.boss
    game.player.move(safe)
    interrupted.set_physics_process(false)
    for _i in 240:
        interrupted._physics_process(COMBAT_DT)
        if _crown_visible(system):
            break
    var warned := _crown_visible(system)
    game.stats.dead = true
    game.stats.died.emit()
    await process_frame
    _check(warned and not is_instance_valid(interrupted) and not _crown_visible(system)
        and not is_instance_valid(game.mobs.encounter_actor) and world.contacts.locations.is_empty()
        and signals == _profile_flags(game), "Morte do jogador durante a coroa libera tudo, sem sinais antigos")
    game.stats.dead = false
    if not _challenge_odran(game):
        _check(false, "Morte do jogador não deve consumir o desafio final")
        return
    var finished: Node3D = system.boss
    game.player.move(safe)
    finished.set_physics_process(false)
    for _i in 1000:
        finished._physics_process(COMBAT_DT)
        if finished.phase == &"exposed":
            finished.hurt(999.0, safe)
            break
    _check(finished.hp <= 0.0 and not finished.is_physics_processing() and not _crown_visible(system)
        and not is_instance_valid(game.mobs.encounter_actor) and world.contacts.locations.is_empty(),
        "Vitória desliga ataque e registra o fim do encontro imediatamente")
    await create_timer(2.5).timeout
    if not is_instance_valid(system.restoration):
        _check(false, "Vitória deve mostrar o pórtico restaurado")
        return
    var portal: Node3D = system.restoration
    var transform_snapshot := portal.global_transform
    var restored_mesh := _restoration_geometry(portal)
    _check(_portal_passage(world, portal), "Pórtico visual oferece vão caminhável de chão a 1,8 m")
    var disk_meta: Dictionary = game.save_manager.load_meta(game.world_id)
    _check(disk_meta.get("odran_victory") == "0,1" and disk_meta.get("odran_ritual") == "0,1"
        and int(disk_meta.get("version", 0)) == 3 and game.save_manager.chunk_format(disk_meta) == 1,
        "Manifesto real registra vitória canônica, região do ritual e preserva v3/CBT1")
    _check(game.save_attempts == 2 and game.events == 1 and not is_instance_valid(finished)
        and system.get_child_count() == 1 and system.get_child(0) == portal and not restored_mesh.is_empty(),
        "Uma gravação e um evento de vitória; corpo some e só fica o pórtico estático")
    var after := await _idle(game)
    before = world.counters()
    for i in 80:
        game.player.move(GARDEN_FEET + GARDEN_STEP * float(i & 1))
    var won_movement: Vector3i = world.counters() - before
    var same_light := light == _lighting(world, points)
    var same_voxels := voxels == _terrain_hashes(world)
    _check(after == Vector3i.ZERO and won_movement == Vector3i.ZERO and world.desired_writes == 0 and world.lighting_writes == 0
        and same_light and points.size() == 42 and same_voxels and _same_garden_chunks(game, disk_chunks)
        and game.inventory.serialize() == bag and _snapshot(game.root_grotto) == original_garden,
        "Pós-vitória sem sondas; 42 pontos luz/spawn, CBT1/terreno/overlay e seis selos intocados")
    game.player.move(above, true)
    await process_frame
    _check(not is_instance_valid(portal) and system.get_child_count() == 0, "Saída remove a restauração da cena")
    var reopened := _duel_fixture(game.world_id)
    reopened.player.move(GARDEN_FEET, true)
    await process_frame
    var restore_idle := await _idle(reopened)
    var stable: Node3D = reopened.odran_encounter.restoration
    _check(is_instance_valid(stable) and stable.global_transform.is_equal_approx(transform_snapshot)
        and _restoration_geometry(stable) == restored_mesh and reopened.odran_encounter.get_child_count() == 1
        and not is_instance_valid(reopened.odran_encounter.pedestal) and not is_instance_valid(reopened.odran_encounter.boss)
        and restore_idle == Vector3i.ZERO and reopened.save_attempts == 0 and reopened.events == 0
        and reopened.inventory.serialize() == bag,
        "Novo controlador lendo manifesto restaura o mesmo pórtico no mesmo lugar, sem ator ou nova gravação")
    reopened.queue_free()
    await process_frame
    combat.erase("safe")
    print("ODRAN_COMBAT ", JSON.stringify(combat))
    print("ODRAN_LIFECYCLE arm_us=", armed_us, " arm_columns_voxels_readiness=", armed_reads,
        " outside=", quiet_out, " idle_unarmed=", unarmed_idle, " idle_altar=", altar_idle,
        " moved=", movement, " paused=", pause_reads, " post_win=", after, " post_win_movement=", won_movement,
        " reopened=", restore_idle,
        " light_spawn=", points.size(), " same_light=", same_light, " same_voxels=", same_voxels,
        " victory_events=", game.events, " victory_writes=", game.save_attempts - 1, " portal=", transform_snapshot.origin)


func _duel_outside(bounds: AABB, at: Vector3) -> Vector3:
    var steps := [Vector3(bounds.position.x - 0.12, at.y, at.z), Vector3(bounds.end.x + 0.12, at.y, at.z),
        Vector3(at.x, at.y, bounds.position.z - 0.12), Vector3(at.x, at.y, bounds.end.z + 0.12)]
    var best := INF
    var position := Vector3.ZERO
    for candidate: Vector3 in steps:
        var distance := candidate.distance_to(Vector3(49.5, 15.0, 201.5))
        if distance < best:
            position = candidate
            best = distance
    return position


func _challenge_odran(game: DuelFixture) -> bool:
    var system := game.odran_encounter
    if not is_instance_valid(system.pedestal):
        return false
    var at: Vector3 = system.pedestal.global_position
    for delta: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.FORWARD, Vector3.BACK]:
        var feet := at + delta + Vector3.UP * 0.001
        if not system.duel_bounds.has_point(feet) or not _walkable(game.world, feet):
            continue
        game.player.move(feet)
        var eye := feet + Vector3.UP * 1.62
        var dir := eye.direction_to(at + Vector3.UP * 0.32)
        var target: Dictionary = game.world.raycast(eye, dir, 3.5)
        if system.use_in_view(eye, dir, 3.5, target) and is_instance_valid(system.boss):
            return true
    return false


func _walkable(world: Node, at: Vector3) -> bool:
    var k := Vector3i(at.floor())
    return (preload("res://scripts/voxel/block_database.gd").is_solid_block(world.get_block(k.x, k.y - 1, k.z))
        and world.get_block(k.x, k.y, k.z) == 0 and world.get_block(k.x, k.y + 1, k.z) == 0)


func _restoration_geometry(portal: Node3D) -> Array:
    var entries := []
    for p: MeshInstance3D in portal.find_children("*", "MeshInstance3D", true, false):
        if p.mesh != null:
            entries.append([p.position, p.mesh.get_aabb(), p.mesh.get_surface_count()])
    if portal is MeshInstance3D and portal.mesh is ArrayMesh:
        var mesh := (portal as MeshInstance3D).mesh as ArrayMesh
        var buffers := mesh.surface_get_arrays(0)
        entries.append([mesh.get_aabb(), mesh.get_surface_count(), _tris(mesh),
            hash(buffers[Mesh.ARRAY_VERTEX]), hash(buffers[Mesh.ARRAY_INDEX]), hash(buffers[Mesh.ARRAY_COLOR])])
    return entries


func _portal_passage(world: Node, portal: Node3D) -> bool:
    if not portal is MeshInstance3D or not portal.mesh is ArrayMesh:
        return false
    var mesh := (portal as MeshInstance3D).mesh as ArrayMesh
    if mesh.get_surface_count() != 1 or _tris(mesh) > 250:
        return false
    var buffers := mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = buffers[Mesh.ARRAY_VERTEX]
    var indices: PackedInt32Array = buffers[Mesh.ARRAY_INDEX]
    for i in range(0, indices.size(), 3):
        var a: Vector3 = vertices[indices[i]]
        var b: Vector3 = vertices[indices[i + 1]]
        var c: Vector3 = vertices[indices[i + 2]]
        if minf(a.y, minf(b.y, c.y)) < 1.8 and minf(a.x, minf(b.x, c.x)) < 0.30:
            if maxf(a.x, maxf(b.x, c.x)) > -0.30:
                return false
    var center := portal.global_position + Vector3.UP * 0.001
    var axis := portal.global_basis.z
    var step := GardenBody.new()
    step.pos = center - axis * 0.75
    var before := step.pos
    step.move(world, axis * 1.5)
    return _walkable(world, before) and _walkable(world, step.pos) and step.pos.distance_to(center + axis * 0.75) < 0.005


func _crown_visible(system: Node3D) -> bool:
    return is_instance_valid(system.warning) and system.warning.is_visible_in_tree()


func _odran_meshes(actor: Node3D) -> Dictionary:
    var meshes := {}
    for p: MeshInstance3D in actor.find_children("*", "MeshInstance3D", true, false):
        if p.mesh != null:
            meshes[p.get_instance_id()] = p.mesh.get_instance_id()
    return meshes


func _profile_odran(game: DuelFixture, actor: Node3D) -> Dictionary:
    var world := game.world
    var system := game.odran_encounter
    var arena: Dictionary = system.arena
    var origin: Vector3 = arena.ring_origin
    var gap: Vector3 = arena.gap_axis
    var home := origin + gap * 2.0 + Vector3.UP * 0.001
    var hit := origin + Vector3(-gap.z, 0.0, gap.x) * 2.0 + Vector3.UP * 0.001
    var other := origin - gap * 2.0 + Vector3.UP * 0.001
    for position: Vector3 in [home, hit, other]:
        _check(system.duel_bounds.has_point(position) and _walkable(world, position),
            "Pés certificados caminham no mesmo raio 2 com faixa segura/oposta: " + str(position))
    for safe: Vector3 in [home, other]:
        var body := GardenBody.new()
        body.pos = hit
        body.move(world, safe - hit)
        _check(body.pos.distance_to(safe) < 0.003, "Voxels permitem caminhar rumo às duas aberturas")
    game.player.move(home)
    actor.set_physics_process(false)
    var samples: Array[int] = []
    var ring_samples: Array[int] = []
    var reads_per_tick: Array[int] = []
    var marks := {"warn": [], "ring": [], "stage": 1, "cleared": 0, "deflected": 0, "damaged": 0}
    actor.telegraph.connect(func(p: Vector3, axis: Vector3, r: float, a: float, duration: float) -> void:
        marks.warn = [p, axis, r, a, duration]
        marks.stage = actor.ritual_stage)
    actor.ring_advanced.connect(func(p: Vector3, axis: Vector3, ri: float, ro: float, a: float, q: float) -> void:
        marks.ring = [p, axis, ri, ro, a, q])
    actor.cleared.connect(func() -> void: marks.cleared += 1)
    actor.deflected.connect(func() -> void: marks.deflected += 1)
    actor.damaged.connect(func(_amount: float) -> void: marks.damaged += 1)
    var views := {}
    var meshes := {}
    var actor_meshes := _odran_meshes(actor)
    var stage1 := 0
    var stage2 := 0
    var directions := []
    var damage_cycles := []
    var phase_counts := {}
    var warnings := 0
    var fronts := 0
    var bad_shapes := 0
    var bad_motion := 0
    var bad_damage := 0
    var stale_reads := 0
    var total_voxels := 0
    var total_chunks := 0
    var total_columns := 0
    var inside := home
    var armed: Array = []
    var warned_at := 0
    var prev_outer := -1.0
    var stage_locked := 1
    var crossed := false
    var guard_worked := false
    var phase_changed_in_warning := false
    var hits := 0
    world.read_bounds = system.duel_bounds.grow(1.0)
    world.outside_reads = 0
    world.rays = 0
    for frame in COMBAT_TICKS:
        var before: Vector3i = world.counters()
        var previous: StringName = actor.phase
        var hp_stage: int = actor.ritual_stage
        var old_hits: int = game.player.hits
        marks.warn = []
        marks.ring = []
        world.measuring = true
        var time := Time.get_ticks_usec()
        actor._physics_process(COMBAT_DT)
        var elapsed := Time.get_ticks_usec() - time
        world.measuring = false
        var delta: Vector3i = world.counters() - before
        total_voxels += delta.y
        total_chunks += delta.z
        total_columns += delta.x
        samples.append(elapsed)
        reads_per_tick.append(delta.y)
        phase_counts[String(actor.phase)] = phase_counts.get(String(actor.phase), 0) + 1
        if actor.phase == &"ring":
            ring_samples.append(elapsed)
        elif marks.ring.is_empty():
            stale_reads += delta.y

        if hp_stage != actor.ritual_stage:
            phase_changed_in_warning = not marks.warn.is_empty() and crossed and actor.ritual_stage == 2
        if not marks.warn.is_empty():
            warnings += 1
            armed = marks.warn.duplicate()
            warned_at = frame
            prev_outer = -1.0
            hits = 0
            stage_locked = marks.stage
            var signed_axis: Vector3 = armed[1]
            var sign: int = 1 if signed_axis.dot(gap) > 0.99 else -1 if signed_axis.dot(gap) < -0.99 else 0
            directions.append(sign)
            if stage_locked == 1:
                stage1 += 1
                bad_motion += int(sign != 1 or crossed)
            else:
                stage2 += 1
                bad_motion += int(sign != (-1 if stage2 % 2 else 1) or not crossed)
            var dodge := home if sign == 1 else other
            inside = hit if damage_cycles.size() % 2 == 0 else dodge
            game.player.global_position = inside
            if not _crown_matches(system, armed, [], views, meshes):
                bad_shapes += 1
            if not guard_worked:
                var old: float = actor.hp
                actor.hurt(1.0, inside)
                guard_worked = old == actor.hp and marks.deflected == 1

        var front: Array = marks.ring
        if not front.is_empty():
            fronts += 1
            var width: float = front[3] - front[2]
            if (armed.is_empty() or not front[0].is_equal_approx(armed[0]) or not front[1].is_equal_approx(armed[1])
                    or absf(front[4] - armed[3]) > 0.001 or front[3] > armed[2] + 0.001
                    or front[3] < prev_outer - 0.001 or width < 0.0 or width > 0.541
                    or actor.ritual_stage != stage_locked):
                bad_motion += 1
            if prev_outer < 0.0 and absf((frame - warned_at) * COMBAT_DT - armed[4]) > 0.075:
                bad_motion += 1
            prev_outer = front[3]
            if not _crown_matches(system, armed, front, views, meshes):
                bad_shapes += 1
        var tick_damage: int = game.player.hits - old_hits
        if tick_damage:
            hits += tick_damage
            if tick_damage != 1 or front.is_empty() or not _in_harmful_ring(front, inside):
                bad_damage += 1
        if previous == &"ring" and actor.phase == &"exposed":
            damage_cycles.append(hits)
            if prev_outer < float(armed[2]) - 0.002:
                bad_motion += 1
            if damage_cycles.size() == 2:
                var stage_before: int = actor.ritual_stage
                actor.hurt(33.0, inside)
                crossed = actor.hp < 32.0 and actor.hp > 0.0 and actor.ritual_stage == stage_before
                _check(crossed and marks.damaged == 1 and stage_before == 1,
                    "Cruzar 50% com golpe real durante a abertura não adianta a mudança de estágio")
    var alternates := damage_cycles.size() >= 6
    for i in damage_cycles.size():
        alternates = alternates and damage_cycles[i] == (1 if i % 2 == 0 else 0)
    _check(alternates and guard_worked and crossed and phase_changed_in_warning and stage1 == 2 and stage2 >= 4
        and marks.cleared >= damage_cycles.size() and bad_motion == 0 and bad_damage == 0,
        "Guarda, cruzamento de 50%, lacuna no mesmo raio, troca só em novo aviso e alternância na fase 2")
    _check(bad_shapes == 0 and views.size() == 1 and meshes.size() == 2 and _odran_meshes(actor) == actor_meshes,
        "Uma coroa e duas malhas reaproveitadas, reconstrução por uniforms/UV confirma lacuna, raios e direção")
    _check(total_columns == 0 and total_chunks == 0 and world.outside_reads == 0
        and stale_reads == 0 and world.rays == damage_cycles.count(1) and reads_per_tick.max() <= 12,
        "Só há sondas locais nas colisões do anel; o quarto/aviso/abertura não faz polling")
    return {"safe": home, "samples": samples.size(), "p50_p95_us": _percentiles(samples),
        "ring_samples": ring_samples.size(), "ring_p50_p95_us": _percentiles(ring_samples) if fronts else [],
        "phase_ticks": phase_counts, "telegraphs": warnings, "ring_updates": fronts, "gap_directions": directions,
        "phase1": stage1, "phase2": stage2, "hits_per_crown": damage_cycles, "max_reads": reads_per_tick.max(),
        "total_voxels": total_voxels, "raycasts": world.rays, "outside_reads": world.outside_reads,
        "mesh_errors": bad_shapes, "motion_errors": bad_motion, "bad_damage": bad_damage,
        "warning_nodes": views.size(), "warning_meshes": meshes.size(), "actor_meshes": actor_meshes.size()}


func _in_harmful_ring(front: Array, feet: Vector3) -> bool:
    var origin: Vector3 = front[0]
    var gap: Vector3 = front[1]
    var planar := Vector2(feet.x - origin.x, feet.z - origin.z)
    var radius := planar.length()
    var angle := absf(Vector2(gap.x, gap.z).angle_to(planar))
    return radius >= front[2] - 0.002 and radius <= front[3] + 0.002 and angle > front[4]


func _crown_matches(system: Node3D, warn: Array, front: Array, nodes: Dictionary, meshes: Dictionary) -> bool:
    if not _crown_visible(system) or not system.warning is MeshInstance3D:
        return false
    var view: MeshInstance3D = system.warning
    var material := view.material_override as ShaderMaterial
    if material == null or view.mesh == null or view.mesh.get_surface_count() != 1:
        return false
    nodes[view.get_instance_id()] = true
    var mesh_id := view.mesh.get_instance_id()
    var origin: Vector3 = warn[0] if front.is_empty() else front[0]
    var gap_axis: Vector3 = warn[1] if front.is_empty() else front[1]
    var ri: float = 0.0 if front.is_empty() else front[2]
    var ro: float = warn[2] if front.is_empty() else front[3]
    var angle: float = warn[3] if front.is_empty() else front[4]
    var progress: float = 0.0 if front.is_empty() else front[5]
    var basis := view.global_transform.basis
    if not (view.global_position.is_equal_approx(origin + Vector3.UP * 0.031) and gap_axis.is_equal_approx(basis.z)
            and absf(material.get_shader_parameter("radius_in") - ri) < 0.002
            and absf(material.get_shader_parameter("radius_out") - ro) < 0.002
            and absf(material.get_shader_parameter("gap_half_angle") - angle) < 0.002
            and absf(material.get_shader_parameter("travel") - progress) < 0.002):
        return false
    var kind := "warning" if front.is_empty() else "ring"
    if meshes.has(mesh_id):
        return meshes[mesh_id] == kind
    var count: int = view.mesh.surface_get_array_index_len(0)
    if count <= 0 or count > 1200:
        return false
    var arrays := view.mesh.surface_get_arrays(0)
    var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    if uv.is_empty() or uv.size() != arrays[Mesh.ARRAY_VERTEX].size():
        return false
    var closest_gap := INF
    var farthest_angle := 0.0
    var smallest_r := INF
    var largest_r := -INF
    for value: Vector2 in uv:
        if value.x < 0.0 or value.x > 1.0 or value.y < 0.0 or value.y > 1.0:
            return false
        var theta := angle + value.x * (TAU - 2.0 * angle)
        var radius := lerpf(ri, ro, value.y)
        var pos := basis * Vector3(sin(theta) * radius, 0.0, cos(theta) * radius)
        var flat := Vector2(pos.x, pos.z)
        var axis := Vector2(gap_axis.x, gap_axis.z)
        if flat.length_squared() > 0.000000001:
            var a := absf(axis.angle_to(flat))
            if a < angle - 0.002:
                return false
            closest_gap = minf(closest_gap, a)
            farthest_angle = maxf(farthest_angle, a)
        smallest_r = minf(smallest_r, flat.length())
        largest_r = maxf(largest_r, flat.length())
    var matches := absf(closest_gap - angle) < 0.002 and absf(farthest_angle - PI) < 0.04
    matches = matches and absf(largest_r - ro) < 0.002 and (front.is_empty() or absf(smallest_r - ri) < 0.002)
    if matches:
        meshes[mesh_id] = kind
    return matches
