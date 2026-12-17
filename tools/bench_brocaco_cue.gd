extends "res://tools/bench_vitral.gd"
## Godot 4.7.2 --headless -s tools/bench_brocaco_cue.gd [-- --before-cue]
## CPU de script e física real em chunks gerados, sem I/O de save ou medição GPU/FPS.
const RobotCore = preload("res://scripts/entities/brocaco.gd")
const RobotVisual = preload("res://scripts/entities/brocaco_visual.gd")
const MineEncounter = preload("res://scripts/systems/mine_encounter.gd")
const MineLayout = preload("res://scripts/voxel/mine_builder.gd")
const MineIds = preload("res://scripts/core/ids.gd")
const MINE_REGION := Vector2i(-2, 2)
const PHASE_SEQUENCE := [&"idle", &"windup", &"charge", &"stunned", &"recover"]
const LEVELS := [0, 1, 2, 3, 0]
const TURNS := 224
const PER_PHASE := 16

var _before_cue := false
var _extra_nodes := 0
var _effects := 0
var _audio: Node
var _watch_actor: Node3D


class RobotFixture extends VitralFixture:
    var mine_encounter: Node3D


func _run() -> void:
    _before_cue = "--before-cue" in OS.get_cmdline_user_args()
    _audio = root.get_node("Sfx")
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD.replace("reads += 1", """reads += 1
    if radius_active and not bounds.has_point(Vector3(x, y, z)):
        outside_reads += 1""") + """
var rays := 0
var collars := 0
var outside_reads := 0
var radius_active := false
var bounds := AABB()

func collision_height(x: int, y: int, z: int, fz: float = -INF, fx: float = -INF, width: float = 0.0) -> float:
    collars += 1
    if radius_active and not bounds.has_point(Vector3(x, y, z)):
        outside_reads += 1
    return super.collision_height(x, y, z, fz, fx, width)

func raycast(origin: Vector3, dir: Vector3, distance: float, combat: bool = false, liquid: bool = false) -> Dictionary:
    rays += 1
    if radius_active and not bounds.has_point(origin):
        outside_reads += 1
    return super.raycast(origin, dir, distance, combat, liquid)
"""
    if _world_script.reload() != OK:
        quit(1)
        return
    var game := _mine_fixture()
    node_added.connect(_trace_added)
    await _synthetic_poses(game.world)
    await _natural_combat(game)
    node_added.disconnect(_trace_added)
    game.queue_free()
    _audio.stop_playback()
    await process_frame
    await create_timer(0.15).timeout
    _check(_extra_nodes == 0 and _effects == 0 and _light_nodes_created == 0,
        "Sem novos nós na pose, luz 3D, efeito/corpo de colisão ou Timer-nó")
    print("BROCACO_CUE_SUMMARY before=", _before_cue, " failures=", _failures,
        " extra_nodes=", _extra_nodes, " light=", _light_nodes_created, " effects=", _effects)
    quit(int(_failures != 0))


func _mine_fixture() -> RobotFixture:
    var game := RobotFixture.new()
    game.meta = {"cave_layout": 2}
    root.add_child(game)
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
    var layout := MineLayout.encounter_layout(SEED, MINE_REGION)
    var cells := {}
    for n in ["key", "treasure", "arena"]:
        var p: Vector3i = layout[n]
        cells[Vector2i(p.x >> 4, p.z >> 4)] = true
    for n in ["gate", "seal", "shortcut"]:
        for p: Vector3i in layout[n]:
            cells[Vector2i(p.x >> 4, p.z >> 4)] = true
    var center: Vector3i = layout.arena
    for x in range((center.x - 16) >> 4, ((center.x + 16) >> 4) + 1):
        for z in range((center.z - 16) >> 4, ((center.z + 16) >> 4) + 1):
            cells[Vector2i(x, z)] = true
    for p: Vector2i in cells:
        var chunk := Chunk.new(p.x, p.y)
        world.generator.generate_chunk(chunk)
        chunk.compute_heights()
        chunk.scan_torches()
        chunk.state = 1
        chunk.simulating = true
        world.chunks[p] = chunk
    game.mine_encounter = MineEncounter.new()
    game.add_child(game.mine_encounter)
    game.mine_encounter.setup(game)
    for p: Vector2i in cells:
        world.simulation_activated.emit(p)
    return game


func _synthetic_poses(world: Node) -> void:
    var view := RobotVisual.new()
    root.add_child(view)
    _watch_actor = view
    var meshes := _mesh_ids_of(view)
    var sha_mesh := _hash(_mesh_contents(view))
    var seen_materials := {}
    var context := HashingContext.new()
    context.start(HashingContext.HASH_SHA256)
    var before := _counts(world)
    var no_tweens := _tweens_now()
    var serial: int = _audio._voice_serial
    var samples: Array[int] = []
    var misses := 0
    for _c in TURNS:
        for i in PHASE_SEQUENCE.size():
            var phase: StringName = PHASE_SEQUENCE[i]
            var t := Time.get_ticks_usec()
            for j in PER_PHASE:
                var p := float(j) / (PER_PHASE - 1)
                view.set_pose(DT, 1.0 if phase == &"charge" else 0.0, phase, p)
            samples.append(Time.get_ticks_usec() - t)
            # A posição final de cada fase tem hash das peças em ordem fixa.
            context.update(var_to_bytes(_local_pose(view)))
            var p: float = 1.0 if phase == &"windup" else 0.0
            if not _cue_equals(view, LEVELS[i], p):
                misses += 1
            if not _before_cue:
                seen_materials[view._lamp.material_override.get_instance_id()] = true
    _check(meshes.size() == 8 and meshes == _mesh_ids_of(view) and _counts(world) == before
        and _tweens_now() == no_tweens and _audio._voice_serial == serial and misses == 0
        and not view.is_processing() and not view.is_physics_processing(),
        "1.120 transições de pose: nenhum novo recurso, processo, som ou leitura de mundo")
    _check(_material_only_lamp(view), "A única substituição de material está no AmberEyes")
    if not _before_cue:
        _check(seen_materials.size() == 1 and _test_uniform_dedup(view),
            "Mesmo material local, trocas do aviso apenas nos degraus quantizados")
        # Segunda instância para testar independência, fora do contador de criações
        # de pose; a instância principal continua com os mesmos 8 nós.
        var other := RobotVisual.new()
        root.add_child(other)
        _check(other._lamp.material_override != view._lamp.material_override
            and other._lamp.material_override.shader == view._lamp.material_override.shader
            and _mesh_signature_equal(view, other),
            "Shader/recurso de malha compartilhado; os uniforms não vazam entre Brocaços")
        other.queue_free()
    print("BROCACO_CUE_SYNTHETIC cycles=", TURNS, " transitions=", TURNS * PHASE_SEQUENCE.size(),
        " pose_steps=", TURNS * PHASE_SEQUENCE.size() * PER_PHASE, " nodes=", meshes.size(),
        " distinct_meshes=", _distinct_meshes(meshes), " local_shader_materials=", seen_materials.size(),
        " shape_sha256=", sha_mesh, " pose_sha256=", context.finish().hex_encode(),
        " per_16_calls_p50_p95_us=", _percentiles(samples), " world_delta=", _counts(world) - before)
    _watch_actor = null
    view.queue_free()
    await process_frame


func _natural_combat(game: RobotFixture) -> void:
    var world := game.world
    var system := game.mine_encounter
    var original := _terrain_hashes(world)
    var layout: Dictionary = MineLayout.encounter_layout(SEED, MINE_REGION)
    var at := Vector3(layout.arena) + Vector3(0.5, 0.0, 0.5)
    var far := at + Vector3.UP * 72.0
    var before := _counts(world)
    game.player.move(far, true)
    await _ticks_for(10)
    _check(not is_instance_valid(system.boss) and before == _counts(world), "Mina com chave ausente sem ator ou leituras")
    if not system.use_marker(layout.key - Vector3i.UP):
        _check(false, "Marcador real da chave não reconhecido em fixture")
        return
    var dir := _pick_axis(world, at)
    if dir == Vector3.ZERO:
        _check(false, "Arena natural não tem faixa axial certificada")
        return
    var target := at + dir * 3.22
    var side := Vector3(-dir.z, 0.0, dir.x)
    var dodged := target + side * 3.15
    game.player.move(target, true)
    var actor: Node3D = system.boss
    if not is_instance_valid(actor):
        _check(false, "Controlador da Mina não invocou o ator real")
        return
    world.radius_active = true
    world.bounds = AABB(at - Vector3(8, 3, 8), Vector3(16, 8, 16))
    var view: Node3D = actor._visual
    _watch_actor = actor
    var build_ids := _mesh_ids_of(view)
    var no_tweens := _tweens_now()
    var start_serial: int = _audio._voice_serial
    var activity := _counts(world)
    var state := {"phases": [], "mode_errors": 0, "start": 0, "audio": [], "last_serial": start_serial}
    var phase_event := func(next: StringName) -> void:
        state.phases.append(next)
        if next == &"windup":
            state.start = Engine.get_physics_frames()
    actor.phase_changed.connect(phase_event)
    if not await _await_phase(actor, &"windup", 180):
        _check(false, "A preparação física não começou")
        return
    _pull_audio(actor, state)
    await _ticks_for(8)
    var frozen := _local_pose(view)
    var frozen_mode := _uniform_values(view)
    var paused_counts := _counts(world)
    var held_clock: float = actor._phase_time
    var gain: int = _audio._voice_serial
    var pause_frame := Engine.get_physics_frames()
    paused = true
    await create_timer(0.23, true).timeout
    var pause_ticks := Engine.get_physics_frames() - pause_frame
    _check(actor.phase == &"windup" and actor._phase_time == held_clock and _local_pose(view) == frozen
        and _uniform_values(view) == frozen_mode and _counts(world) == paused_counts
        and _audio._voice_serial == gain, "Pausa do motor congela pose, visor, som e leituras")
    paused = false
    game.player.global_position = dodged
    var motion := HashingContext.new()
    motion.start(HashingContext.HASH_SHA256)
    var charge_tick := 0
    for _i in 480:
        _pull_audio(actor, state)
        motion.update(var_to_bytes([actor.phase, actor.global_transform, _local_pose(view)]))
        if actor.phase == &"charge" and charge_tick == 0:
            charge_tick = Engine.get_physics_frames()
        if not _natural_uniforms(actor, view):
            state.mode_errors += 1
        if actor.phase == &"stunned":
            break
        await physics_frame
    var stun: bool = actor.phase == &"stunned"
    var border: bool = (actor.body.blocked_x or actor.body.blocked_z
        or absf((actor.global_position - at).dot(dir) - (4.65 - RobotCore.BODY_RADIUS)) <= 0.02)
    _check(stun and border and state.phases == [&"windup", &"charge", &"stunned"] and state.mode_errors == 0
        and actor._charge_dir.dot(dir) > 0.999 and game.player.hits == 0
        and absf(float(charge_tick - int(state.start) - pause_ticks) / Engine.physics_ticks_per_second - 0.90) < 0.06
        and _tweens_now() == no_tweens and _mesh_ids_of(view) == build_ids,
        "Ciclo real: preparação fixa, esquiva sem dano, carga para no limite e atordoa")
    var first_audio: Array = state.audio.duplicate()
    _check(_audio_titles(first_audio) == ["panel_open", "break_stone"], "Cues naturais do preparo e atordoamento, sem repetição")
    if stun:
        actor.hurt(6.0, dodged)
        _check(actor.hp == RobotCore.MAX_HP - 6.0, "Atordoado recebe dano integral")
    var combat_delta := _counts(world) - activity
    var motion_hash := motion.finish().hex_encode()
    # Fora da subarena de alvo, mas sem enviar evento de streaming: o próprio
    # core completa o assentamento finito antes de desinstalarmos o encontro.
    game.player.global_position = at + dir * 6.1
    var outside_start := _counts(world)
    await _ticks_for(15)
    var resting := _local_pose(view)
    var neutral := _uniform_values(view)
    var no_writes := true
    if not _before_cue:
        var mat := view._lamp.material_override as ShaderMaterial
        mat.set_shader_parameter("cue_fill", 0.54321)
        await _ticks_for(12)
        no_writes = absf(float(mat.get_shader_parameter("cue_fill")) - 0.54321) < 0.001
        mat.set_shader_parameter("cue_fill", neutral[1])
    else:
        await _ticks_for(12)
    _check(actor.phase == &"idle" and resting == _local_pose(view) and _uniform_values(view) == neutral
        and no_writes and _counts(world) == outside_start and _audio._voice_serial == gain + 1,
        "Fora do alvo, assentamento termina e não reescreve o shader nem faz novas leituras")
    actor.phase_changed.disconnect(phase_event)
    world.radius_active = false
    game.player.move(far, true)
    _watch_actor = null
    await process_frame
    _check(not is_instance_valid(actor) and not is_instance_valid(game.mobs.encounter_actor)
        and world.contacts.locations.is_empty(), "Evento real de saída libera ator, contato e registro")
    print("BROCACO_CUE_REAL pose_sha256=", motion_hash, " phase_cue_sha256=", _hash([state.phases, first_audio]),
        " audio=", first_audio, " delta=", combat_delta, " pause_ticks=", pause_ticks, " stop_dir=", dir)
    await _contact_and_drop(game, at, target, far, no_tweens)
    var same_terrain := _terrain_hashes(world) == original
    print("BROCACO_CUE_WORLD same_terrain=", same_terrain, " block_writes=", world.desired_writes,
        " lighting_writes=", world.lighting_writes, " combat_reads_outside_bounds=", world.outside_reads)
    _check(same_terrain and world.desired_writes == 0 and world.lighting_writes == 0
        and world.outside_reads == 0, "Terreno/luz e limite local de sondas preservados")


func _contact_and_drop(game: RobotFixture, at: Vector3, target: Vector3, far: Vector3,
        no_tweens: Dictionary) -> void:
    var system := game.mine_encounter
    var world := game.world
    game.player.move(target, true)
    var actor: Node3D = system.boss
    if not is_instance_valid(actor):
        _check(false, "Segunda entrada não instanciou combate")
        return
    var view: Node3D = actor._visual
    _watch_actor = actor
    var serial: int = _audio._voice_serial
    var records := {"audio": [], "last_serial": serial}
    var started_at := _counts(world)
    world.radius_active = true
    for _i in 200:
        _pull_audio(actor, records)
        if game.player.hits > 0:
            break
        await physics_frame
    _check(actor.phase == &"recover" and game.player.hits == 1 and game.player.damage == RobotCore.CHARGE_DAMAGE
        and _audio_titles(records.audio) == ["panel_open", "dig_stone"],
        "A faixa sem esquiva dá um acerto nativo e sinal de pedra no contato")
    # Registrar a vitória atualiza explicitamente as marcas do tesouro e
    # do atalho fora da arena. Não confundir esse evento com polling do duelo.
    var contact_delta := _counts(world) - started_at
    world.radius_active = false
    var checkpoint := _local_pose(view)
    var health_before: float = actor.hp
    actor.hurt(1000.0, target)
    _pull_audio(actor, records)
    _check(actor.phase == &"dead" and health_before == RobotCore.MAX_HP and actor.hp == 0.0
        and not actor.is_physics_processing() and _tweens_now().size() == no_tweens.size() + 1,
        "Derrota conserva um único Tween de queda já existente, sem tick do ator")
    await _ticks_for(12)
    var middle := _local_pose(view)
    paused = true
    await create_timer(0.18, true).timeout
    _check(middle != checkpoint and _local_pose(view) == middle, "Queda física continua e congela na pausa")
    paused = false
    await _ticks_for(42)
    var settled := _local_pose(view)
    await _ticks_for(9)
    _check(settled != middle and settled == _local_pose(view) and not view._lamp.visible
        and _tweens_now() == no_tweens and not actor.is_physics_processing()
        and _audio_titles(records.audio) == ["panel_open", "dig_stone", "craft"] and game.player.hits == 1,
        "Queda termina imóvel, visor apagado, um evento de contato e um de derrota")
    print("BROCACO_CUE_CONTACT damage=", game.player.damage, " sound_hash=", _hash(records.audio),
        " pose_death_sha256=", _hash([checkpoint, middle, settled]), " combat_delta=", contact_delta,
        " victory_event_delta=", _counts(world) - started_at - contact_delta, " center=", at, " target=", target)
    game.player.move(far, true)
    _watch_actor = null
    await process_frame


func _pick_axis(world: Node, at: Vector3) -> Vector3:
    for axis: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
        var ok := true
        var side := Vector3(-axis.z, 0.0, axis.x)
        for spot: Vector3 in [at + axis * 3.22, at + axis * 3.22 + side * 3.15, at + axis * 3.22 - side * 3.15]:
            var cell := Vector3i(spot.floor())
            if (world.get_block(cell.x, cell.y, cell.z) != MineIds.AIR
                    or world.get_block(cell.x, cell.y + 1, cell.z) != MineIds.AIR
                    or world.get_block(cell.x, cell.y - 1, cell.z) == MineIds.AIR):
                ok = false
        if ok:
            return axis
    return Vector3.ZERO


func _pull_audio(actor: Node3D, state: Dictionary) -> void:
    for serial in range(int(state.last_serial) + 1, int(_audio._voice_serial) + 1):
        for emitter: AudioStreamPlayer3D in _audio._animal_emitters:
            if emitter.get_meta("order", 0) != serial or emitter.get_meta("source_id", 0) != actor.get_instance_id():
                continue
            for clip in ["panel_open", "break_stone", "dig_stone", "craft"]:
                if emitter.stream == _audio._streams.get(clip):
                    state.audio.append([clip, emitter.global_position, emitter.volume_db,
                        emitter.pitch_scale, emitter.max_distance, emitter.bus])
    state.last_serial = _audio._voice_serial


func _audio_titles(records: Array) -> Array:
    return records.map(func(row: Array) -> String: return row[0])


func _natural_uniforms(actor: Node3D, view: Node3D) -> bool:
    var step := 0.0
    var mode := 0
    match actor.phase:
        &"windup":
            mode = 1
            var elapsed := 1.0 - float(actor._phase_time) / float(actor._phase_duration)
            step = float(int(clampf(elapsed, 0.0, 1.0) * 12.0)) / 12.0
        &"charge":
            mode = 2
        &"stunned":
            mode = 3
    return _cue_equals(view, mode, step)


func _test_uniform_dedup(view: Node3D) -> bool:
    view.set_pose(0.0, 0.0, &"windup", 0.31)
    var mat := view._lamp.material_override as ShaderMaterial
    mat.set_shader_parameter("cue_fill", 0.56789)
    mat.set_shader_parameter("cue_mode", 19)
    view.set_pose(0.0, 0.0, &"windup", 0.32)
    var untouched := (absf(float(mat.get_shader_parameter("cue_fill")) - 0.56789) < 0.001
        and int(mat.get_shader_parameter("cue_mode")) == 19)
    view.set_pose(0.0, 0.0, &"windup", 0.35)
    var advanced := (absf(float(mat.get_shader_parameter("cue_fill")) - 4.0 / 12.0) < 0.001
        and int(mat.get_shader_parameter("cue_mode")) == 19)
    view.set_pose(0.0, 0.0, &"idle", 0.0)
    return untouched and advanced and _cue_equals(view, 0, 0.0)


func _cue_equals(view: Node3D, mode: int, p: float) -> bool:
    var state := _uniform_values(view)
    return state.is_empty() if _before_cue else state.size() == 2 and state[0] == mode and absf(state[1] - p) < 0.001


func _uniform_values(view: Node3D) -> Array:
    var mat := view._lamp.material_override as ShaderMaterial
    return [] if mat == null else [int(mat.get_shader_parameter("cue_mode")), float(mat.get_shader_parameter("cue_fill"))]


func _material_only_lamp(view: Node3D) -> bool:
    for m: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
        if not _before_cue and m == view._lamp:
            if not m.material_override is ShaderMaterial:
                return false
        elif m.material_override != null:
            return false
    return true


func _hash(value: Variant) -> String:
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    h.update(var_to_bytes(value))
    return h.finish().hex_encode()


func _local_pose(view: Node3D) -> Array:
    var data: Array = [view._body.transform, view._head.transform, view._drill.transform, view._lamp.transform,
        view._lamp.visible]
    for leg: Node3D in view._legs:
        data.append(leg.transform)
    return data


func _mesh_ids_of(view: Node3D) -> Array[int]:
    var out: Array[int] = []
    for m: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
        out.append(m.mesh.get_instance_id())
    return out


func _mesh_signature_equal(a: Node3D, b: Node3D) -> bool:
    return _mesh_ids_of(a) == _mesh_ids_of(b)


func _distinct_meshes(meshes: Array[int]) -> int:
    var ids := {}
    for id in meshes:
        ids[id] = true
    return ids.size()


func _mesh_contents(view: Node3D) -> Array:
    var out := []
    for m: MeshInstance3D in view.find_children("*", "MeshInstance3D", true, false):
        out.append(m.mesh.surface_get_arrays(0))
    return out


func _tweens_now() -> Dictionary:
    var result := {}
    for t: Tween in get_processed_tweens():
        if is_instance_valid(t) and t.is_valid() and t.is_running():
            result[t.get_instance_id()] = true
    return result


func _ticks_for(n: int) -> void:
    for _i in n:
        await physics_frame


func _await_phase(actor: Node3D, phase: StringName, n: int) -> bool:
    for _i in n:
        if actor.phase == phase:
            return true
        await physics_frame
    return false


func _counts(world: Node) -> Vector4i:
    return Vector4i(world.reads, world.active_queries, world.rays, world.collars)


func _trace_added(node: Node) -> void:
    _trace_light(node)
    if is_instance_valid(_watch_actor) and _watch_actor.is_ancestor_of(node):
        _extra_nodes += 1
    if node is Timer or node is Light3D or node is CollisionObject3D or node is GPUParticles3D or node is CPUParticles3D:
        _effects += 1
