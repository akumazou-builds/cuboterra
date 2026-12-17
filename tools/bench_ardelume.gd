extends "res://tools/bench_ferrum.gd"
## Controlador, malha e ator reais em uma Fornalha gerada, sem saves.
## --headless --fixed-fps 60 -s tools/bench_ardelume.gd
## Tempos de CPU do tick de combate, não incluem GPU, I/O, Windows ou FPS.
const EMBER_SYSTEM := "res://scripts/systems/ardelume_encounter.gd"
const EMBER_CORE := "res://scripts/entities/ardelume_boss.gd"
const EmberBody = preload("res://scripts/voxel/voxel_body.gd")
const FURNACE := Vector2i(-1, 4)
const FURNACE_ENTRY := Vector3(-94.5, 14.001, 560.5)
const EMBER_TICKS := 2220
const ANGLE_TOL := 0.002

var _unexpected_nodes := 0


class EmberFixture extends BaronFixture:
    var ardelume_encounter: Node3D


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    if not ResourceLoader.exists(EMBER_CORE) or not ResourceLoader.exists(EMBER_SYSTEM):
        _check(false, "Integrar Ardelume antes da bancada")
        quit(1)
        return
    _boss_script = load(EMBER_CORE)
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
        _check(false, "Instrumentação da bancada indisponível")
        quit(1)
        return
    var game := _ember_fixture({})
    if is_instance_valid(game.ardelume_encounter):
        node_added.connect(_trace_ember)
        await _exercise_ember(game)
        node_added.disconnect(_trace_ember)
    game.queue_free()
    await process_frame
    await create_timer(0.15).timeout
    _check(_light_nodes_created == 0 and _unexpected_nodes == 0,
        "Nenhuma luz 3D, partícula, timer-nó ou colisão de fogo")
    print("ARDELUME_BENCH_SUMMARY light_nodes=", _light_nodes_created,
        " effect_or_collision_nodes=", _unexpected_nodes, " failures=", _failures)
    quit(int(_failures != 0))


func _trace_ember(node: Node) -> void:
    _trace_light(node)
    if node is Timer or node is CPUParticles3D or node is GPUParticles3D or node is CollisionObject3D:
        _unexpected_nodes += 1


func _ember_fixture(saved: Dictionary) -> EmberFixture:
    var game := EmberFixture.new()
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
    var center := Network.center(FURNACE.x, FURNACE.y, SEED)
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
    var script: Script = load(EMBER_SYSTEM)
    if script == null or not script.can_instantiate():
        _check(false, "Controlador Ardelume não compilou")
        return game
    game.ardelume_encounter = script.new()
    game.add_child(game.ardelume_encounter)
    game.ardelume_encounter.setup(game)
    return game


func _exercise_ember(game: EmberFixture) -> void:
    var world := game.world
    var system := game.ardelume_encounter
    var above := FURNACE_ENTRY + Vector3.UP * 64.0
    game.player.move(above, true)
    var flags := game.meta.duplicate(true)
    var signals := _signal_counts(game)
    await process_frame
    var samples := _ember_light_samples(game.root_grotto.plan, FURNACE_ENTRY)
    var light_before := _lighting(world, samples)
    var terrain_before := _terrain_hashes(world)
    var outside := await _stationary(game)
    _check(outside == Vector3i.ZERO and system.get_child_count() == 0 and _ticking(system) == 0,
        "Fora das Fornalhas não existe ator/aviso/tick nem consulta")
    var before: Vector3i = world.counters()
    var start := Time.get_ticks_usec()
    game.player.move(FURNACE_ENTRY, true)
    var entry_us := Time.get_ticks_usec() - start
    var entry: Vector3i = world.counters() - before
    await process_frame
    if not is_instance_valid(system.pedestal):
        _check(false, "Fornalha natural (-1, 4) sem altar em " + str(FURNACE_ENTRY))
        return
    var focus: Node3D = system.pedestal
    _check(system.get_child_count() == 1 and system.get_child(0) == focus and _ticking(system) == 0
        and not is_instance_valid(system.boss) and not is_instance_valid(system.warning),
        "Explorar a Fornalha cria só o altar, sem ator/aviso/tick")
    var idle := await _stationary(game)
    before = world.counters()
    for i in 80:
        game.player.move(FURNACE_ENTRY + Vector3.RIGHT * float(i & 1))
    var moved: Vector3i = world.counters() - before
    _check(idle == Vector3i.ZERO and moved == Vector3i.ZERO and system.pedestal == focus and flags == game.meta,
        "Repouso e 80 movimentos ao redor do altar não leem ou gravam, nem recriam apresentação")
    var refs: Dictionary = system.arena.duplicate(true)
    if not _activate_ember(game):
        _check(false, "Mira com raio real não invocou o Ardelume")
        return
    var actor: Node3D = system.boss
    _check(_count_actors(system) == 1 and game.mobs.encounter_actor == actor
        and world.contacts.locations.size() == 1 and not _overlay_visible(system),
        "Uma interação instala um ator+contato; o aviso nem existe antes do primeiro ataque")
    var combat := _profile_ember(game, actor)
    if not combat.has("safe"):
        return
    var safe: Vector3 = combat.safe
    var hp: float = actor.hp
    var meshes := _mesh_ids(actor)
    var outside_bounds := _outside_arena(game, refs.bounds, safe)
    game.player.move(outside_bounds)
    var paused := await _stationary(game)
    _check(system.boss == actor and not actor.is_physics_processing() and not _overlay_visible(system)
        and paused == Vector3i.ZERO and world.contacts.locations.is_empty() and _ticking(system) == 0,
        "Sair só do duelo suspende ator/listener sem ler voxels ou deixar contato/faixa")
    game.player.move(safe, true)
    _check(actor.is_physics_processing() and actor.hp == hp and _mesh_ids(actor) == meshes,
        "Reentrada na arena mantém ator, vida e malhas")
    game.player.move(above, true)
    await process_frame
    _check(not is_instance_valid(actor) and system.get_child_count() == 0 and _signal_counts(game) == signals
        and world.contacts.locations.is_empty(), "Sair do salão libera ator, aviso e contato sem acumular sinais")

    game.player.move(FURNACE_ENTRY, true)
    await process_frame
    if not _activate_ember(game):
        _check(false, "O duelo interrompido deve poder ser tentado novamente")
        return
    var interrupted: Node3D = system.boss
    game.player.move(safe)
    interrupted.set_physics_process(false)
    for _i in 300:
        interrupted._physics_process(DT)
        if _overlay_visible(system):
            break
    var warned := _overlay_visible(system)
    game.stats.dead = true
    game.stats.died.emit()
    await process_frame
    _check(warned and not is_instance_valid(interrupted) and not _overlay_visible(system)
        and not is_instance_valid(game.mobs.encounter_actor) and world.contacts.locations.is_empty()
        and _signal_counts(game) == signals, "Derrota do jogador no aviso solta tudo e não deixa callback antigo")
    game.stats.dead = false
    if not _activate_ember(game):
        _check(false, "Novo desafio válido após morte simulada do jogador")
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
        "Vitória desliga ataque imediatamente e solta o registro")
    await create_timer(2.1).timeout
    _check(game.saves == 1 and game.events == 1 and not is_instance_valid(defeated)
        and system.get_child_count() == 1 and system.get_child(0) == system.reward_pedestal
        and not is_instance_valid(system.pedestal) and _signal_counts(game) == signals,
        "Queda finita deixa só o pedestal do selo, com um evento de vitória e um snapshot de save")
    var won_idle := await _stationary(game)
    var same_light := light_before == _lighting(world, samples)
    var same_terrain := terrain_before == _terrain_hashes(world)
    _check(samples.size() == 42 and light_before[0][0] == 1 and light_before[1][0] == 7
        and same_light and same_terrain and world.desired_writes == 0 and world.lighting_writes == 0
        and _light_nodes_created == 0 and won_idle == Vector3i.ZERO,
        "42 pontos luz/hostis e terreno intocados pela luta; nenhum fogo/lava novo e zero leituras pós-vitória")
    var decoded: Variant = JSON.parse_string(game.saved_meta)
    if decoded is Dictionary:
        var reopened := _ember_fixture(decoded)
        reopened.player.move(FURNACE_ENTRY, true)
        await process_frame
        var reopened_idle := await _stationary(reopened)
        var restored_encounter: Node3D = reopened.ardelume_encounter
        _check(reopened_idle == Vector3i.ZERO and restored_encounter.get_child_count() == 1
            and restored_encounter.get_child(0) == restored_encounter.reward_pedestal
            and not is_instance_valid(restored_encounter.pedestal)
            and not is_instance_valid(reopened.mobs.encounter_actor),
            "Manifesto vencido reinstala só o pedestal do selo, sem ator, aviso ou altar")
        reopened.queue_free()
        await process_frame
    else:
        _check(false, "A fixture não recebeu snapshot de vitória")
    combat.erase("safe")
    print("ARDELUME_COMBAT ", JSON.stringify(combat))
    print("ARDELUME_LIFECYCLE entry_us=", entry_us, " entry_columns_voxels_readiness=", entry,
        " outside=", outside, " idle_altar=", idle, " local_moves=", moved, " suspended=", paused,
        " idle_won=", won_idle, " light_spawn_samples=", samples.size(), " same_light=", same_light,
        " same_terrain=", same_terrain, " writes=", world.desired_writes, " light_nodes=", _light_nodes_created)


func _activate_ember(game: EmberFixture) -> bool:
    var system := game.ardelume_encounter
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


func _outside_arena(game: EmberFixture, bounds: AABB, safe: Vector3) -> Vector3:
    var center: Vector3 = Vector3(game.root_grotto.plan.center) + Vector3(0.5, 0.0, 0.5)
    var best := Vector3(bounds.position.x - 0.15, safe.y, safe.z)
    var positions := [best, Vector3(bounds.end.x + 0.15, safe.y, safe.z),
        Vector3(safe.x, safe.y, bounds.position.z - 0.15), Vector3(safe.x, safe.y, bounds.end.z + 0.15)]
    var nearest := INF
    for pos: Vector3 in positions:
        var d := Vector2(pos.x - center.x, pos.z - center.z).length_squared()
        if not bounds.has_point(pos) and d < nearest:
            nearest = d
            best = pos
    return best


func _ember_light_samples(plan: Dictionary, feet: Vector3) -> Array[Vector3i]:
    var cell := Vector3i(feet.floor())
    var data: Array[Vector3i] = [cell, Vector3i(cell.x, 127, cell.z)]
    for site: Dictionary in plan.get("candidates", []):
        for offset: int in [-1, 0, 1, 2, 3]:
            var point: Vector3i = Vector3i(site.cell) + Vector3i.UP * offset
            if point not in data and data.size() < 42:
                data.append(point)
    return data


func _profile_ember(game: EmberFixture, actor: Node3D) -> Dictionary:
    var world := game.world
    var system := game.ardelume_encounter
    var arena: Dictionary = system.arena
    var axis: Vector3 = arena.fan_axis
    var anchor: Vector3 = arena.fan_origin
    var walkable := _arena_cells(world, arena.bounds, floori(anchor.y))
    var starting := _front_floor(anchor, axis, walkable)
    if starting == Vector3.INF:
        _check(false, "Palco natural não tem pé seco à frente de Ardelume")
        return {}
    game.player.move(starting)
    actor.set_physics_process(false)
    var signal_state := {"announced": [], "current": [], "clears": 0, "deflected": 0, "damaged": 0}
    actor.telegraph.connect(func(center: Vector3, ahead: Vector3, reach: float, angle: float,
            duration: float) -> void: signal_state.announced = [center, ahead, reach, angle, duration])
    actor.sweep_advanced.connect(func(center: Vector3, ahead: Vector3, inner: float, outer: float,
            angle: float, progress: float) -> void: signal_state.current = [center, ahead, inner, outer, angle, progress])
    actor.cleared.connect(func() -> void: signal_state.clears += 1)
    actor.deflected.connect(func() -> void: signal_state.deflected += 1)
    actor.damaged.connect(func(_value: float) -> void: signal_state.damaged += 1)
    var warn_ids := {}
    var warn_mesh := {}
    var original_actor := _mesh_ids(actor)
    var events := {"telegraphs": 0, "arcs": 0, "radial_errors": 0, "hit_errors": 0, "mesh_errors": 0,
        "windup_tick_reads": 0, "exposed_tick_reads": 0, "successful_dodges": 0}
    var tick_samples: Array[int] = []
    var sweep_samples: Array[int] = []
    var voxel_samples: Array[int] = []
    var hit_cycles: Array[int] = []
    var paths := []
    var phases := {}
    var armed: Array = []
    var ready_at := 0
    var tier := 0
    var hits := 0
    var locked_at := starting
    var total_reads := 0
    var total_columns := 0
    var total_chunks := 0
    var guard := false
    var exposed := false
    var previous_outer := -1.0
    var final_front := []
    world.read_bounds = system.duel_bounds.grow(2.0)
    world.outside_reads = 0
    world.rays = 0
    for frame in EMBER_TICKS:
        var previous: Vector3i = world.counters()
        var phase_before: StringName = actor.phase
        var previous_hits: int = game.player.hits
        signal_state.announced = []
        signal_state.current = []
        world.measuring = true
        var start := Time.get_ticks_usec()
        actor._physics_process(DT)
        var took := Time.get_ticks_usec() - start
        world.measuring = false
        var delta: Vector3i = world.counters() - previous
        total_columns += delta.x
        total_reads += delta.y
        total_chunks += delta.z
        tick_samples.append(took)
        voxel_samples.append(delta.y)
        phases[String(actor.phase)] = phases.get(String(actor.phase), 0) + 1
        if actor.phase == &"sweep":
            sweep_samples.append(took)
        if phase_before == &"windup" and actor.phase == &"windup" and signal_state.announced.is_empty():
            events.windup_tick_reads += delta.y
        if phase_before == &"exposed" and actor.phase == &"exposed":
            events.exposed_tick_reads += delta.y

        if not signal_state.announced.is_empty():
            events.telegraphs += 1
            armed = signal_state.announced.duplicate()
            ready_at = frame
            hits = 0
            previous_outer = -1.0
            final_front = []
            var options := _hit_and_dodge(world, armed, walkable)
            if options.size() != 2:
                _check(false, "Sem área atingível e rota de esquiva angular na Fornalha real: " + str(armed))
                return {}
            locked_at = options[1] if tier % 2 else options[0]
            paths.append([str(options[0]), str(options[1])])
            game.player.global_position = locked_at
            if not _fan_geometry(system, armed, [], warn_ids, warn_mesh):
                events.mesh_errors += 1
            if not guard:
                var before: float = actor.hp
                actor.hurt(1.0, locked_at)
                guard = is_equal_approx(before, actor.hp)

        var front: Array = signal_state.current
        if not front.is_empty():
            events.arcs += 1
            if previous_outer < 0.0 and (armed.is_empty() or absf((frame - ready_at) * DT - armed[4]) > 0.08):
                events.radial_errors += 1
            if not _arc_matches(armed, front, previous_outer):
                events.radial_errors += 1
            previous_outer = front[3]
            final_front = front
            if not _fan_geometry(system, armed, front, warn_ids, warn_mesh):
                events.mesh_errors += 1
        var tick_hits: int = game.player.hits - previous_hits
        if tick_hits > 0:
            hits += tick_hits
            if tick_hits != 1 or front.is_empty() or not _inside_front(front, locked_at):
                events.hit_errors += 1

        if phase_before == &"sweep" and actor.phase == &"exposed":
            if final_front.is_empty() or absf(float(final_front[3]) - float(armed[2])) > 0.012:
                events.radial_errors += 1
            if tier % 2 == 1 and hits == 0:
                events.successful_dodges += 1
            tier += 1
            hit_cycles.append(hits)
            game.player.global_position = starting
            if not exposed:
                var before: float = actor.hp
                actor.hurt(1.0, starting)
                exposed = actor.hp < before and actor.hp > 0.0
    var alternate := hit_cycles.size() >= 5
    for i in hit_cycles.size():
        alternate = alternate and hit_cycles[i] == (0 if i % 2 else 1)
    _check(alternate and events.hit_errors == 0 and guard and exposed
        and signal_state.deflected == 1 and signal_state.damaged == 1,
        "Guarda bloqueia enquanto fechada; abertura recebe dano e alterna um hit com esquiva no mesmo raio")
    _check(events.radial_errors == 0 and events.mesh_errors == 0 and warn_ids.size() == 1
        and warn_mesh.size() <= 2 and events.telegraphs >= hit_cycles.size()
        and signal_state.clears >= hit_cycles.size() and _mesh_ids(actor) == original_actor,
        "Leque e frente visuais usam a mesma área/trava, um aviso e até duas malhas reaproveitadas")
    _check(total_columns == 0 and total_chunks == 0 and world.outside_reads == 0
        and world.rays == hit_cycles.count(1) and events.windup_tick_reads == 0 and events.exposed_tick_reads == 0 and voxel_samples.max() <= 32,
        "Nenhuma sonda global/tick do aviso; só consultas limitadas no duelo e pelo caminho de ataque")
    var same_direction_safe := false
    if not armed.is_empty():
        var last_options := _hit_and_dodge(world, armed, walkable)
        if last_options.size() == 2:
            locked_at = last_options[1]
            same_direction_safe = true
    return {"safe": locked_at if same_direction_safe else starting, "samples": EMBER_TICKS,
        "tick_p50_p95_us": _percentiles(tick_samples),
        "sweep_p50_p95_us": _percentiles(sweep_samples) if not sweep_samples.is_empty() else [],
        "sweep_ticks": sweep_samples.size(), "reads_p50_p95": _percentiles(voxel_samples),
        "total_voxels": total_reads, "maximum_reads": voxel_samples.max(), "raycasts": world.rays,
        "out_of_bounds": world.outside_reads, "column_reads": total_columns, "chunk_checks": total_chunks,
        "warning_nodes": warn_ids.size(), "warning_meshes": warn_mesh.size(), "actor_meshes": original_actor.size(),
        "phases": phases, "clears": signal_state.clears, "guard_deflections": signal_state.deflected,
        "exposed_damages": signal_state.damaged, "events": events, "hits_per_sweep": hit_cycles,
        "hit_evasion_paths": paths}


func _arena_cells(world: Node, bounds: AABB, floor_y: int) -> Array[Vector3]:
    var points: Array[Vector3] = []
    for x in range(floori(bounds.position.x), ceili(bounds.end.x)):
        for z in range(floori(bounds.position.z), ceili(bounds.end.z)):
            var p := Vector3(x + 0.5, floor_y + 0.001, z + 0.5)
            if bounds.has_point(p) and _floor_clear(world, p):
                points.append(p)
    return points


func _front_floor(origin: Vector3, axis: Vector3, walkable: Array[Vector3]) -> Vector3:
    var best := INF
    var point := Vector3.INF
    for p: Vector3 in walkable:
        var relative := Vector2(p.x - origin.x, p.z - origin.z)
        var r := relative.length()
        if r < 1.3:
            continue
        var a := absf(Vector2(axis.x, axis.z).angle_to(relative))
        var error := 2.0 * absf(r - 2.4) + a
        if a < 0.32 and error < best:
            best = error
            point = p
    return point


func _hit_and_dodge(world: Node, warn: Array, walkable: Array[Vector3]) -> Array[Vector3]:
    var hit: Array[Vector3] = []
    var dodge: Array[Vector3] = []
    var origin: Vector3 = warn[0]
    var axis: Vector3 = warn[1]
    var angles := Vector2(axis.x, axis.z)
    for p: Vector3 in walkable:
        var offset := Vector2(p.x - origin.x, p.z - origin.z)
        var r := offset.length()
        if r < 1.15 or r > warn[2] - 0.10 or absf(p.y - origin.y) > 0.12:
            continue
        var a := absf(angles.angle_to(offset))
        if a < warn[3] - 0.045:
            hit.append(p)
        elif a > warn[3] + 0.045 and a < warn[3] + 0.85:
            dodge.append(p)
    var best := INF
    var answer: Array[Vector3] = []
    for inside: Vector3 in hit:
        for aside: Vector3 in dodge:
            var inner_distance := origin.distance_to(inside)
            var outer_distance := origin.distance_to(aside)
            var d := inside.distance_to(aside)
            var score := d + 1.1 * absf(inner_distance - outer_distance)
            if score < best and d <= 2.2 and _walkable_step(world, inside, aside):
                best = score
                answer = [inside, aside]
    return answer


func _walkable_step(world: Node, from: Vector3, to: Vector3) -> bool:
    var body := EmberBody.new()
    body.pos = from
    body.move(world, to - from)
    return body.pos.distance_to(to) < 0.005


func _inside_front(front: Array, feet: Vector3) -> bool:
    var origin: Vector3 = front[0]
    var axis: Vector3 = front[1]
    var offset := Vector2(feet.x - origin.x, feet.z - origin.z)
    var radius := offset.length()
    var ahead := Vector2(axis.x, axis.z)
    var angle := absf(ahead.angle_to(offset))
    return radius >= front[2] - 0.002 and radius <= front[3] + 0.002 and angle <= front[4] + ANGLE_TOL


func _arc_matches(warn: Array, front: Array, last_outer: float) -> bool:
    if warn.is_empty():
        return false
    var width: float = front[3] - front[2]
    return (front[0].is_equal_approx(warn[0]) and front[1].is_equal_approx(warn[1])
        and absf(front[4] - warn[3]) < ANGLE_TOL and front[2] >= 0.0 and width >= 0.0 and width <= 0.595
        and front[3] <= warn[2] + 0.012 and front[3] >= last_outer - 0.001
        and front[5] >= 0.0 and front[5] <= 1.0)


func _fan_geometry(system: Node, warn: Array, front: Array, instance_ids: Dictionary,
        mesh_info: Dictionary) -> bool:
    if not _overlay_visible(system) or not system.warning is MeshInstance3D:
        return false
    var view: MeshInstance3D = system.warning
    var material := view.material_override as ShaderMaterial
    if material == null or view.mesh == null or view.mesh.get_surface_count() != 1:
        return false
    instance_ids[view.get_instance_id()] = true
    var mesh_key := view.mesh.get_instance_id()
    var center: Vector3 = warn[0] if front.is_empty() else front[0]
    var axis: Vector3 = warn[1] if front.is_empty() else front[1]
    var inner: float = 0.0 if front.is_empty() else front[2]
    var outer: float = warn[2] if front.is_empty() else front[3]
    var angle: float = warn[3] if front.is_empty() else front[4]
    var progress: float = 0.0 if front.is_empty() else front[5]
    var basis := view.global_transform.basis
    if not (view.global_position.is_equal_approx(center + Vector3.UP * 0.03)
            and axis.is_equal_approx(basis.z)
            and absf(material.get_shader_parameter("radius_in") - inner) < 0.002
            and absf(material.get_shader_parameter("radius_out") - outer) < 0.002
            and absf(material.get_shader_parameter("half_angle") - angle) < ANGLE_TOL
            and absf(material.get_shader_parameter("travel") - progress) < 0.002):
        return false
    var kind := "warning" if front.is_empty() else "sweep"
    if mesh_info.has(mesh_key):
        return mesh_info[mesh_key] == kind
    var index_count: int = view.mesh.surface_get_array_index_len(0)
    if index_count <= 0 or index_count > 600:
        return false
    var arrays := view.mesh.surface_get_arrays(0)
    var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    if uv.is_empty() or uv.size() != arrays[Mesh.ARRAY_VERTEX].size():
        return false
    var a_min := INF
    var a_max := -INF
    var r_min := INF
    var r_max := -INF
    for vertex: Vector2 in uv:
        if vertex.x < 0.0 or vertex.x > 1.0 or vertex.y < 0.0 or vertex.y > 1.0:
            return false
        # Equação do vertex shader, que redimensiona uma única malha.
        var a := (2.0 * vertex.x - 1.0) * angle
        var r := lerpf(inner, outer, vertex.y)
        var at := basis * Vector3(sin(a) * r, 0.0, cos(a) * r)
        var observed_axis := Vector2(axis.x, axis.z)
        var planar := Vector2(at.x, at.z)
        if planar.length_squared() > 0.000000001:
            var signed := observed_axis.angle_to(planar)
            a_min = minf(a_min, signed)
            a_max = maxf(a_max, signed)
        r_min = minf(r_min, planar.length())
        r_max = maxf(r_max, planar.length())
    var matches := (absf(a_min + angle) < ANGLE_TOL and absf(a_max - angle) < ANGLE_TOL
        and absf(r_max - outer) < 0.002
        and (front.is_empty() or absf(r_min - inner) < 0.002))
    if matches:
        mesh_info[mesh_key] = kind
    return matches
