extends SceneTree
## Custo isolado de apresentação/duelo, sem render ou saves.
## Execute após importar assets: --headless -s tools/bench_dona_brota.gd
const VISUAL_PATH := "res://scripts/entities/dona_brota_visual.gd"
const DT := 1.0 / 60.0
const ENCOUNTER_PATH := "res://scripts/systems/dona_brota_encounter.gd"
const RootPlan = preload("res://scripts/voxel/root_grotto_plan.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const Chunk = preload("res://scripts/voxel/voxel_chunk.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Ids = preload("res://scripts/core/ids.gd")
const SEED := 1557406479
const REGION := Vector2i(-2, 3)
const COMBAT_TICKS := 2400
const ROUNDS := 90
const WARM := 10
const PHASES := [&"idle", &"windup", &"eruption", &"exposed"]
const FRAMES := [24, 60, 23, 96]
var visual: Node3D
var visual_added := 0


class PoseOwner extends Node3D:
    signal damaged(amount: float)


class GrottoEvents extends Node:
    signal interior_entered(region: Vector2i, plan: Dictionary)
    signal interior_exited


class StatsFixture extends Node:
    signal died
    var dead := false


class MobsFixture extends Node:
    var encounter_actor: Node3D


class TargetFixture extends Node3D:
    signal moved_cell(position_in_world: Vector3)
    signal teleported(position_in_world: Vector3)
    var creative := false
    var spectator := false
    var hits := 0
    var taken := 0.0

    func take_damage(amount: float, _point: Vector3, _knockback: float) -> void:
        hits += 1
        taken += amount


class GameFixture extends Node3D:
    var world: Node3D
    var player := TargetFixture.new()
    var stats := StatsFixture.new()
    var root_grotto := GrottoEvents.new()
    var mobs := MobsFixture.new()
    var hud := self
    var meta := {}
    var started := true
    var creative := false

    func add_message(_text: String) -> void:
        pass

    func count_event(_text: String) -> void:
        pass

    func save_game() -> bool:
        return true


func _initialize() -> void:
    call_deferred("_run")


func _run() -> void:
    if not ResourceLoader.exists(VISUAL_PATH):
        push_error("Visual da Dona Brota ausente")
        quit(1)
        return
    var failures := await _measure_visual()
    failures += await _measure_combat()
    print("BROTA_BENCH_RESULT failures=", failures)
    quit(int(failures != 0))


func _measure_visual() -> int:
    var model := load(VISUAL_PATH)
    var owner := PoseOwner.new()
    root.add_child(owner)
    visual = model.new()
    var start := Time.get_ticks_usec()
    owner.add_child(visual)
    var creation_us := Time.get_ticks_usec() - start
    var ids := _mesh_ids(visual)
    var budget := _geometry(visual)
    var n_steps := 0
    var failures := int(ids.is_empty() or _self_tick(visual))
    node_added.connect(_observe_visual)
    var samples: Array[int] = []
    var end_by_phase := {}
    var fields: Array[Array] = [[], [], [], []]
    for i in range(ROUNDS + WARM):
        var trace_begin := Time.get_ticks_usec()
        for index in PHASES.size():
            var begin := Time.get_ticks_usec()
            var frames: int = FRAMES[index]
            for frame in frames:
                visual.set_pose(DT, PHASES[index], float(frame) / (frames - 1))
            if i >= WARM:
                fields[index].append(Time.get_ticks_usec() - begin)
        if i >= WARM:
            samples.append(Time.get_ticks_usec() - trace_begin)
    var extents := {}
    for index in PHASES.size():
        var steps: int = FRAMES[index]
        n_steps += steps
        var phase: StringName = PHASES[index]
        var extrema := AABB()
        for tick in steps:
            visual.set_pose(DT, phase, float(tick) / (steps - 1))
            if tick == 0 or tick == steps - 1 or tick % 6 == 0:
                var pose_bounds := _bounds(visual)
                extrema = pose_bounds if tick == 0 else extrema.merge(pose_bounds)
        end_by_phase[phase] = _poses(visual)
        extents[phase] = extrema
    failures += int(end_by_phase[&"idle"] == end_by_phase[&"eruption"])
    var active_ids := _mesh_ids(visual)
    visual.set_pose(0.0, &"dead", 1.0)
    await create_timer(1.0).timeout
    var at_rest := _poses(visual)
    await create_timer(0.25).timeout
    var stable := at_rest == _poses(visual)
    failures += int(ids != active_ids or ids != _mesh_ids(visual) or visual_added != 0 or not stable or _self_tick(visual))
    print("BROTA_VISUAL mesh_nodes=", ids.size(), " distinct_meshes=", budget.distinct,
        " surfaces=", budget.surfaces, " triangles=", budget.triangles, " created_us=",creation_us,
        " new_nodes_after_ready=", visual_added, " self_tick=", _self_tick(visual), " settled=", stable,
        " cycles=", samples.size(), " steps_per_cycle=", n_steps, " p50_p95_cycle_us=", _percentiles(samples),
        " failures=", failures)
    for index in PHASES.size():
        print("BROTA_POSE phase=", PHASES[index], " steps=", FRAMES[index], " p50_p95_us=", _percentiles(fields[index]),
            " sampled_bounds=", extents[PHASES[index]])
    node_added.disconnect(_observe_visual)
    owner.queue_free()
    await process_frame
    return failures


func _measure_combat() -> int:
    if not ResourceLoader.exists(ENCOUNTER_PATH):
        push_error("Controlador de Dona Brota ausente")
        return 1
    var gen := Terrain.new(SEED, 1.0, false, 2)
    var plan := RootPlan.plan(gen, REGION)
    if plan.is_empty():
        push_error("Gruta de referência não foi selecionada")
        return 1
    var game := GameFixture.new()
    root.add_child(game)
    game.world = load("res://scripts/voxel/voxel_world.gd").new()
    game.add_child(game.world)
    game.add_child(game.player)
    game.add_child(game.stats)
    game.add_child(game.root_grotto)
    game.add_child(game.mobs)
    game.world.set_process(false)
    game.world.generator = gen
    game.world.seed_value = SEED
    game.world._solid_tbl = Blocks.SOLID
    var center: Vector3i = plan.center
    var center_chunk := Vector2i(center.x >> 4, center.z >> 4)
    for x in range(center_chunk.x - 1, center_chunk.x + 2):
        for z in range(center_chunk.y - 1, center_chunk.y + 2):
            var chunk := Chunk.new(x, z)
            gen.generate_chunk(chunk)
            chunk.state = 1
            chunk.simulating = true
            game.world.chunks[Vector2i(x, z)] = chunk
    var encounter: Node3D = load(ENCOUNTER_PATH).new()
    game.add_child(encounter)
    encounter.setup(game)
    var errors := int(is_instance_valid(encounter.boss) or is_instance_valid(encounter.warning)
        or encounter.is_processing() or encounter.is_physics_processing())
    game.root_grotto.interior_entered.emit(REGION, plan)
    var setup_ok: bool = not encounter.arena.is_empty() and is_instance_valid(encounter.marker)
    if not setup_ok:
        push_error("Arena/pedestal ausente após entrar na Gruta de referência")
        game.queue_free()
        await process_frame
        return 1
    errors += int(is_instance_valid(encounter.boss) or is_instance_valid(encounter.warning))
    var pedestal: Vector3i = encounter.arena.pedestal
    var point := Vector3(pedestal) + Vector3(0.5, 0.15, 0.5)
    var accepted: bool = encounter.use_in_view(point + Vector3.BACK * 2.0, Vector3.FORWARD, 3.0,
        {"pos": pedestal - Vector3i.UP, "dist": 2.0})
    if not accepted or not is_instance_valid(encounter.boss):
        push_error("Interação não ativou Dona Brota")
        game.queue_free()
        await process_frame
        return errors + 1
    var boss: Node3D = encounter.boss
    var bounds: AABB = encounter.arena.bounds
    game.player.global_position = _target_for(game.world, bounds, boss.global_position)
    game.player.moved_cell.emit(game.player.global_position)
    errors += int(not bounds.has_point(game.player.global_position) or not boss.is_physics_processing())
    # Uma execução controlada dos ticks com os callbacks/nós reais.
    boss.set_physics_process(false)
    var counts := {"warnings": 0, "cleared": 0, "visible_at_event": 0, "unexpected_visibility": 0}
    var warning_owners := {}
    var warning_resources := {}
    var eruption_nodes := {}
    var eruption_resources := {}
    var phases_seen := {}
    boss.telegraph.connect(func(_origin: Vector3, _radius: float, _duration: float) -> void:
        counts.warnings += 1
        if boss.phase != &"windup":
            counts.unexpected_visibility += 1
        if is_instance_valid(encounter.warning) and encounter.warning.is_visible_in_tree():
            counts.visible_at_event += 1
            warning_owners[encounter.warning.get_instance_id()] = true
            warning_resources[encounter.warning.mesh.get_instance_id()] = true)
    boss.telegraph_cleared.connect(func() -> void:
        counts.cleared += 1
        if is_instance_valid(encounter.warning) and encounter.warning.is_visible_in_tree():
            counts.unexpected_visibility += 1)
    boss.eruption_at.connect(func(_origin: Vector3, _radius: float) -> void:
        if is_instance_valid(encounter.eruption):
            eruption_nodes[encounter.eruption.get_instance_id()] = true
            eruption_resources[encounter.eruption.mesh.get_instance_id()] = true)
    var samples: Array[int] = []
    for _i in COMBAT_TICKS:
        var begin := Time.get_ticks_usec()
        boss._physics_process(DT)
        samples.append(Time.get_ticks_usec() - begin)
        phases_seen[boss.phase] = true
        if is_instance_valid(encounter.warning) and encounter.warning.is_visible_in_tree() and boss.phase != &"windup":
            counts.unexpected_visibility += 1
    errors += int(counts.warnings < 2 or counts.cleared < 2 or counts.warnings != counts.visible_at_event
        or counts.unexpected_visibility != 0 or warning_owners.size() != 1 or warning_resources.size() != 1
        or eruption_nodes.size() != 1 or eruption_resources.size() != 1 or not phases_seen.has(&"exposed"))
    var inside: Vector3 = game.player.global_position
    var hp_before: float = boss.hp
    boss.hurt(4.0, inside)
    var wounded: float = boss.hp
    var ids_before := _mesh_ids(boss)
    var warning_id: int = encounter.warning.get_instance_id()
    var to_outside := Vector3(bounds.end.x + 0.2, inside.y, inside.z)
    var warning_count_before: int = counts.warnings
    game.player.global_position = to_outside
    game.player.moved_cell.emit(to_outside)
    var boundary_suspended: bool = (encounter.boss == boss and not boss.is_physics_processing()
        and not boss._active and not encounter.warning.visible and boss.hp == wounded and _mesh_ids(boss) == ids_before)
    await create_timer(0.50).timeout
    boundary_suspended = boundary_suspended and counts.warnings == warning_count_before and not encounter.eruption.visible
    game.player.global_position = inside
    game.player.teleported.emit(inside)
    var boundary_resumed: bool = (encounter.boss == boss and boss.is_physics_processing()
        and boss._active and boss.hp == wounded and _mesh_ids(boss) == ids_before)
    # Confirma que o mesmo círculo volta no primeiro novo aviso, sem duplicar.
    boss.set_physics_process(false)
    for _i in 120:
        boss._physics_process(DT)
        if counts.warnings > warning_count_before:
            break
    boundary_resumed = boundary_resumed and counts.warnings == warning_count_before + 1 \
        and encounter.warning.get_instance_id() == warning_id and wounded > 0.0 and wounded < hp_before
    errors += int(not boundary_suspended or not boundary_resumed)
    var warning_geo := _geometry(encounter)
    var warning_mesh: MeshInstance3D = encounter.warning
    var eruption_mesh: MeshInstance3D = encounter.eruption
    var warning_tris := 0
    if is_instance_valid(warning_mesh):
        var data := warning_mesh.mesh.surface_get_arrays(0)
        var indices: Variant = data[Mesh.ARRAY_INDEX]
        warning_tris = (indices.size() if indices != null and not indices.is_empty() else data[Mesh.ARRAY_VERTEX].size()) / 3
    var warnings_before: int = counts.warnings
    boss.set_physics_process(true)
    game.root_grotto.interior_exited.emit()
    var paused_immediately := not boss.is_physics_processing() and not boss.is_visible_in_tree()
    errors += int(not paused_immediately or is_instance_valid(encounter.boss) or is_instance_valid(encounter.warning)
        or is_instance_valid(encounter.eruption) or is_instance_valid(game.mobs.encounter_actor))
    for _i in 5:
        await physics_frame
    var empty_after: bool = (_mesh_ids(encounter).is_empty() and not is_instance_valid(boss)
        and not is_instance_valid(warning_mesh) and not is_instance_valid(eruption_mesh))
    errors += int(not empty_after or counts.warnings != warnings_before)
    print("BROTA_COMBAT ticks=", COMBAT_TICKS, " p50_p95_tick_us=", _percentiles(samples), " phases=", phases_seen.keys(),
        " telegraphs=", counts.warnings, " cleared=", counts.cleared, " warning_nodes=", warning_owners.size(),
        " warning_resources=", warning_resources.size(), " warning_triangles=", warning_tris,
        " eruption_nodes=", eruption_nodes.size(), " eruption_resources=", eruption_resources.size(),
        " boundary_suspended=", boundary_suspended, " boundary_resumed=", boundary_resumed,
        " mesh_surfaces_at_run_end=", warning_geo.surfaces, " player_hits=", game.player.hits,
        " paused_immediately=", paused_immediately, " empty_after=", empty_after, " failures=", errors)
    game.queue_free()
    await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    return errors


func _target_for(world: Node3D, bounds: AABB, boss_position: Vector3) -> Vector3:
    for offset: Vector3 in [Vector3(3.0, 0.0, 0.0), Vector3(-3.0, 0.0, 0.0),
            Vector3(0.0, 0.0, 3.0), Vector3(0.0, 0.0, -3.0)]:
        var p := boss_position + offset
        if not bounds.has_point(p):
            continue
        var cell := Vector3i(p.floor())
        if (world.get_block(cell.x, cell.y - 1, cell.z) == Ids.AIR
                or world.get_block(cell.x, cell.y, cell.z) != Ids.AIR
                or world.get_block(cell.x, cell.y + 1, cell.z) != Ids.AIR):
            continue
        return p
    return bounds.get_center()


func _observe_visual(node: Node) -> void:
    if visual.is_ancestor_of(node):
        visual_added += 1


func _mesh_ids(model: Node) -> Dictionary:
    var ids := {}
    for child: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        if child.mesh != null:
            ids[child.get_instance_id()] = child.mesh.get_instance_id()
    return ids


func _poses(model: Node) -> Dictionary:
    var poses := {}
    for child: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        poses[child.get_instance_id()] = [child.global_transform, child.visible]
    return poses


## Amostra os vértices transformados, em vez de expandir uma AABB
## pronunciadamente maior ao inclinar copa/folhas. Fora da janela cronometrada.
func _bounds(model: Node3D) -> AABB:
    var aabb := AABB()
    var assigned := false
    for child: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        if child.mesh == null or not child.is_visible_in_tree():
            continue
        var local := model.global_transform.affine_inverse() * child.global_transform
        for surface_index in child.mesh.get_surface_count():
            var arrays := child.mesh.surface_get_arrays(surface_index)
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            for point in vertices:
                var position: Vector3 = local * point
                aabb = aabb.expand(position) if assigned else AABB(position, Vector3.ZERO)
                assigned = true
    return aabb


func _geometry(model: Node) -> Dictionary:
    var distinct := {}
    var triangles := 0
    var surfaces := 0
    for child: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        if child.mesh == null:
            continue
        distinct[child.mesh.get_instance_id()] = true
        for surface_index in child.mesh.get_surface_count():
            surfaces += 1
            var arrays := child.mesh.surface_get_arrays(surface_index)
            var indices: Variant = arrays[Mesh.ARRAY_INDEX]
            var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
            triangles += (indices.size() if indices != null and not indices.is_empty() else vertices.size()) / 3
    return {"distinct": distinct.size(), "triangles": triangles, "surfaces": surfaces}


func _self_tick(model: Node) -> bool:
    if model.is_processing() or model.is_physics_processing():
        return true
    for child: Node in model.find_children("*", "", true, false):
        if child.is_processing() or child.is_physics_processing():
            return true
    return false


func _percentiles(samples: Array) -> Array:
    var sorted := samples.duplicate()
    sorted.sort()
    return [sorted[ceili(sorted.size() * 0.50) - 1], sorted[ceili(sorted.size() * 0.95) - 1]]
