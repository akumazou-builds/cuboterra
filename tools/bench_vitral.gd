extends "res://tools/bench_crystal_cathedral.gd"
## Bancada do controlador real em terreno gerado e alvo de QA. Não grava
## saves nem mede GPU/FPS. --headless -s tools/bench_vitral.gd
const ENCOUNTER_PATH := "res://scripts/systems/vitral_encounter.gd"
const BOSS_PATH := "res://scripts/entities/vitral_boss.gd"
const DT := 1.0 / 60.0
const STEPS := 1500
const FREE_FRAMES := 90

var _boss_script: Script


class Stats extends Node:
    signal died
    var dead := false


class Mobs extends Node:
    var encounter_actor: Node3D


class Target extends PlayerFixture:
    var stats: Stats
    var creative := false
    var spectator := false
    var hits := 0
    var damage := 0.0

    func take_damage(amount: float, _point: Vector3, _push: float) -> void:
        hits += 1
        damage += amount


class VitralFixture extends Node3D:
    var world: Node
    var player := Target.new()
    var stats := Stats.new()
    var mobs := Mobs.new()
    var root_grotto: Node3D
    var vitral_encounter: Node3D
    var hud := self
    var meta := {"cave_layout": 2, "vitral_layout": 1}
    var started := true
    var creative := false
    var spectator := false
    var saves := 0
    var events := 0

    func add_message(_text: String) -> void:
        pass

    func save_game() -> bool:
        saves += 1
        return true

    func count_event(_text: String) -> void:
        events += 1


func _run() -> void:
    root.get_node("Sfx").stop_playback()
    if not ResourceLoader.exists(ENCOUNTER_PATH) or not ResourceLoader.exists(BOSS_PATH):
        _check(false, "controlador e ator Vitral precisam estar integrados")
        quit(1)
        return
    _boss_script = load(BOSS_PATH)
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD.replace("reads += 1", """reads += 1
    if measuring and not read_bounds.has_point(Vector3(x,y,z)):
        outside_reads += 1""") + """
var measuring := false
var outside_reads := 0
var read_bounds := AABB()
"""
    if _world_script.reload() != OK:
        _check(false, "instrumentação do mundo não pôde iniciar")
        quit(1)
        return
    var game := _fixture()
    if game.vitral_encounter == null:
        quit(1)
        return
    node_added.connect(_trace_light)
    await _scenario(game)
    node_added.disconnect(_trace_light)
    game.queue_free()
    await process_frame
    await create_timer(0.16).timeout
    print("VITRAL_BENCH_RESULT failures=", _failures)
    quit(int(_failures != 0))


func _fixture() -> VitralFixture:
    var game := VitralFixture.new()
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
    var center := Network.center(CRYSTAL_REGION.x, CRYSTAL_REGION.y, SEED)
    for x in range((center.x - 26) >> 4, ((center.x + 26) >> 4) + 1):
        for z in range((center.z - 26) >> 4, ((center.z + 26) >> 4) + 1):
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
    var script: Script = load(ENCOUNTER_PATH)
    if script == null or not script.can_instantiate():
        _check(false, "controlador Vitral ainda não compila")
        return game
    game.vitral_encounter = script.new()
    game.add_child(game.vitral_encounter)
    game.vitral_encounter.setup(game)
    return game


func _scenario(game: VitralFixture) -> void:
    var world := game.world
    var encounter := game.vitral_encounter
    var above := CRYSTAL_FEET + Vector3.UP * 64
    game.player.move(above, true)
    await process_frame
    var known_signals := _signal_counts(game)
    var points := _light_points(world, game.root_grotto.plan, Vector3i(CRYSTAL_FEET.floor()))
    var original_light := _lighting(world, points)
    var original_terrain := _terrain_hashes(world)
    var outside := await _stationary(game)
    _check(outside == Vector3i.ZERO and encounter.get_child_count() == 0 and _ticking(encounter) == 0,
        "fora da Catedral: nenhuma apresentação, tick ou leitura")
    var before: Vector3i = world.counters()
    var start := Time.get_ticks_usec()
    game.player.move(CRYSTAL_FEET)
    var pedestal_us := Time.get_ticks_usec() - start
    var entry: Vector3i = world.counters() - before
    await process_frame
    if not is_instance_valid(encounter.pedestal):
        _check(false, "Catedral de referência sem pedestal em " + str(CRYSTAL_FEET))
        return
    var pedestal: Node3D = encounter.pedestal
    _check(encounter.get_child_count() == 1 and encounter.get_child(0) == pedestal
        and not is_instance_valid(encounter.boss) and not is_instance_valid(encounter.warning)
        and _ticking(encounter) == 0, "explorar só cria o pedestal, sem ator/tick/faixa")
    var idle := await _stationary(game)
    _check(idle == Vector3i.ZERO and pedestal == encounter.pedestal and _ticking(encounter) == 0,
        "parado com o pedestal não consulta nem recria cenário")
    before = world.counters()
    for i in 80:
        game.player.move(CRYSTAL_FEET + Vector3(float(i & 1) * 0.2, 0.0, 0.0))
    var movement: Vector3i = world.counters() - before
    _check(movement == Vector3i.ZERO and encounter.pedestal == pedestal,
        "passos na área do pedestal não revalidam sem evento relevante")

    if "--approach-probe" in OS.get_cmdline_user_args():
        _approach_probe(game)
        return
    var focus := pedestal.global_position
    if not _invocar(game, focus):
        _check(false, "interação com pedestal não invocou o Vitral")
        return
    var actor: Node3D = encounter.boss
    await process_frame
    _check(actor.get_script() == _boss_script and _count_actors(encounter) == 1
        and game.mobs.encounter_actor == actor and world.contacts.locations.size() == 1,
        "uma interação cria um único ator registrado e um único contato de combate")
    _invocar(game, focus)
    _check(encounter.boss == actor and _count_actors(encounter) == 1, "segundo uso não duplica o ator")
    var combat: Dictionary = _fight(game, actor)
    var inside: Vector3 = game.player.global_position
    var bounds: AABB = encounter.duel_bounds
    var suspended: Vector3 = Vector3(bounds.end.x + 0.15, inside.y, inside.z)
    var hp: float = actor.hp
    var combat_meshes := _mesh_ids(actor)
    game.player.move(suspended)
    _check(encounter.boss == actor and not actor.is_physics_processing() and not _visible_warning(encounter) and world.contacts.locations.is_empty(),
        "sair da arena mas não da Catedral desliga ator e limpa aviso")
    var suspended_reads := await _stationary(game)
    _check(suspended_reads == Vector3i.ZERO and not _visible_warning(encounter),
        "duelo suspenso fica sem consultas e callbacks tardios")
    game.player.move(inside, true)
    _check(encounter.boss == actor and actor.is_physics_processing() and actor.hp == hp
        and _mesh_ids(actor) == combat_meshes, "voltar à arena mantém ator, HP e malhas")
    game.player.move(above, true)
    _check(not actor.is_physics_processing() and not _visible_warning(encounter)
        and not is_instance_valid(game.mobs.encounter_actor),
        "sair da Catedral interrompe imediatamente ataque/faixa/registro")
    await process_frame
    var leave_clean: bool = not is_instance_valid(actor) and encounter.get_child_count() == 0 \
        and world.contacts.locations.is_empty()
    _check(leave_clean and await _stationary(game) == Vector3i.ZERO and known_signals == _signal_counts(game),
        "saída remove ator e apresentação sem sobrar listeners novos")

    game.player.move(CRYSTAL_FEET, true)
    await process_frame
    var again := is_instance_valid(encounter.pedestal) and _invocar(game, encounter.pedestal.global_position)
    if not again:
        _check(false, "reentrada sem vitória deve permitir invocar um novo Vitral")
        return
    var doomed: Node3D = encounter.boss
    var death_spot := _target(world, encounter.duel_bounds, doomed.global_position)
    game.player.move(death_spot)
    doomed.set_physics_process(false)
    for _i in 250:
        doomed._physics_process(DT)
        if _visible_warning(encounter):
            break
    var warning_before_death := _visible_warning(encounter)
    game.stats.dead = true
    game.stats.died.emit()
    await process_frame
    var player_death_ok: bool = warning_before_death and not is_instance_valid(doomed) and not _visible_warning(encounter) \
        and not is_instance_valid(game.mobs.encounter_actor) and known_signals == _signal_counts(game) \
        and world.contacts.locations.is_empty()
    _check(player_death_ok, "morte do jogador retira imediatamente ator/faixa e não acumula sinais")
    game.stats.dead = false
    if not is_instance_valid(encounter.pedestal) or not _invocar(game, encounter.pedestal.global_position):
        _check(false, "pedestal legítimo pode ser usado após morte do jogador")
        return
    var rebuilt: Node3D = encounter.boss
    var spot := _target(world, encounter.duel_bounds, rebuilt.global_position)
    game.player.move(spot)
    rebuilt.set_physics_process(false)
    for _i in 600:
        rebuilt._physics_process(DT)
        if rebuilt.phase == &"exposed":
            rebuilt.hurt(1000.0, spot)
            break
    _check(not is_instance_valid(game.mobs.encounter_actor) and not rebuilt.is_physics_processing()
        and not _visible_warning(encounter) and rebuilt.hp <= 0.0 and world.contacts.locations.is_empty(),
        "vitória interrompe de imediato ataque, contatos e registro")
    rebuilt.hurt(1000.0, spot)
    await process_frame
    await process_frame
    _check(game.saves == 1 and game.events == 1, "um único evento e save depois do último golpe")
    await create_timer(1.80).timeout
    _check(not is_instance_valid(rebuilt) and not _visible_warning(encounter)
        and _ticking(encounter) == 0 and _count_actors(encounter) == 0,
        "morte finaliza o visual finito, sinais e faixa de ataque")
    game.player.move(above, true)
    await process_frame
    game.player.move(CRYSTAL_FEET, true)
    await process_frame
    _check(not is_instance_valid(encounter.boss) and not is_instance_valid(encounter.pedestal)
        and known_signals == _signal_counts(game), "vitória não rearma o pedestal ou acumula callbacks")
    var after_idle := await _stationary(game)
    var light_ok: bool = original_light == _lighting(world, points) and original_terrain == _terrain_hashes(world)         and world.desired_writes == 0 and world.lighting_writes == 0 and _light_nodes_created == 0
    _check(light_ok and after_idle == Vector3i.ZERO, "luz inteira/terreno intactos e sem leituras depois da vitória")
    print("VITRAL_LOCAL entry_us=", pedestal_us, " entry_columns_voxels_queries=", entry, " outside=", outside,
        " pedestal_idle=", idle, " moves=", movement, " suspended=", suspended_reads,
        " post_victory=", after_idle, " clean_leave=", leave_clean, " same_integer_light=", light_ok,
        " player_death_clean=", player_death_ok, " integer_samples=", points.size(), " light_3d=", _light_nodes_created)
    print("VITRAL_COMBAT ", JSON.stringify(combat))


func _approach_probe(game: VitralFixture) -> void:
    var world := game.world
    var encounter := game.vitral_encounter
    var original: Dictionary = encounter.arena.duplicate()
    var at := Vector3i(Vector3(original.approach).floor()) - Vector3i.UP
    var key := Vector2i(at.x >> 4, at.z >> 4)
    var chunk = world.chunks[key]
    var index := (at.x & 15) + ((at.z & 15) << 4) + (at.y << 8)
    var old: int = chunk.blocks[index]
    chunk.blocks[index] = 0
    world.block_changed.emit(at, old, 0)
    var plan: Script = load("res://scripts/voxel/vitral_arena_plan.gd")
    var expected: Dictionary = plan.resolve(world, game.root_grotto.plan)
    var updated: bool = encounter.arena == expected and encounter.arena != original
    print("VITRAL_APPROACH edited=", at, " original_floor=", old, " prior=", original,
        " resolved=", expected, " installed=", encounter.arena, " updated=", updated)
    _check(old != 0 and updated, "alterar apoio da aproximação retira ou troca o pedestal inválido")
    chunk.blocks[index] = old


func _fight(game: VitralFixture, actor: Node3D) -> Dictionary:
    var encounter := game.vitral_encounter
    var world := game.world
    var bounds: AABB = encounter.duel_bounds
    var spot := _target(world, bounds, actor.global_position)
    game.player.move(spot)
    _check(bounds.has_point(spot) and actor.is_physics_processing(), "ator ativo só com alvo dentro da arena")
    actor.set_physics_process(false)
    # O primeiro aviso pode ter começado no quadro do clique real.
    var warning_started := int(_visible_warning(encounter) and actor.phase == &"windup")
    var event_count := {"telegraph": warning_started, "clear": 0, "attack": 0}
    var warning_ids := {}
    if warning_started > 0:
        warning_ids[encounter.warning.get_instance_id()] = true
    var phases := {}
    actor.telegraph.connect(func(_center: Vector3, _length: float, _width: float, _duration: float) -> void:
        event_count.telegraph += 1
        if is_instance_valid(encounter.warning):
            warning_ids[encounter.warning.get_instance_id()] = true)
    actor.telegraph_cleared.connect(func() -> void: event_count.clear += 1)
    actor.refraction_at.connect(func(_center: Vector3, _length: float, _width: float) -> void:
        event_count.attack += 1)
    var times: Array[int] = []
    var reads: Array[int] = []
    var meshes := _mesh_ids(actor)
    var changed := false
    var hurt := false
    var deflected := false
    world.read_bounds = bounds.grow(3.0)
    world.measuring = true
    var before: Vector3i = world.counters()
    for i in STEPS:
        var read_before: int = world.reads
        var t := Time.get_ticks_usec()
        actor._physics_process(DT)
        times.append(Time.get_ticks_usec() - t)
        reads.append(world.reads - read_before)
        phases[actor.phase] = int(phases.get(actor.phase, 0)) + 1
        if actor.phase == &"windup" and not deflected:
            var shielded: float = actor.hp
            actor.hurt(2.0, spot)
            deflected = actor.hp == shielded
        if actor.phase == &"exposed" and not hurt:
            var hp: float = actor.hp
            actor.hurt(2.0, spot)
            hurt = actor.hp < hp and actor.hp > 0.0
        if i % 120 == 0:
            changed = changed or meshes != _mesh_ids(actor)
    world.measuring = false
    var delta: Vector3i = world.counters() - before
    _check(event_count.telegraph >= 2 and event_count.attack >= 2 and event_count.clear >= 2 and warning_ids.size() == 1
        and phases.has(&"exposed") and hurt and deflected, "aviso único, proteção fora da janela e dano na exposição")
    _check(delta.x == 0 and world.outside_reads == 0 and reads.max() <= 64 and not changed,
        "luta sem replanejamento, sem consultas fora da arena e sem instanciar outras malhas do ator")
    return {
        "ticks": STEPS, "tick_p50_p95_us": _percentiles(times), "reads_p50_p95": _percentiles(reads),
        "max_reads_single_tick": reads.max(), "total_voxel_reads": delta.y,
        "unexpected_far_reads": world.outside_reads, "columns": delta.x, "chunks_checked": delta.z,
        "phases": phases, "warning_nodes": warning_ids.size(), "events": event_count,
        "mesh_nodes": meshes.size(), "target_hits": game.player.hits, "health_after_exposed_hit": actor.hp,
    }


func _invocar(game: VitralFixture, focus: Vector3) -> bool:
    var point := focus + Vector3.UP * 0.15
    var p := focus + Vector3(-0.9, 0.01, 0.9)
    game.player.move(p)
    var eye := p + Vector3.UP * 1.62
    var ray := eye.direction_to(point)
    var hit: Dictionary = game.world.raycast(eye, ray, 3.0)
    game.vitral_encounter.use_in_view(eye, ray, 3.0, hit)
    return is_instance_valid(game.vitral_encounter.boss)


func _target(world: Node3D, bounds: AABB, actor_pos: Vector3) -> Vector3:
    for offset: Vector3 in [Vector3(2.5, 0, 0), Vector3(-2.5, 0, 0), Vector3(0, 0, 2.5), Vector3(0, 0, -2.5)]:
        var p := actor_pos + offset
        var cell := Vector3i(p.floor())
        if bounds.has_point(p) and world.get_block(cell.x, cell.y - 1, cell.z) > 0                 and world.get_block(cell.x, cell.y, cell.z) == 0 and world.get_block(cell.x, cell.y + 1, cell.z) == 0:
            return p
    return Vector3(bounds.get_center().x, actor_pos.y, bounds.get_center().z)


func _stationary(game: VitralFixture) -> Vector3i:
    var before: Vector3i = game.world.counters()
    for _i in FREE_FRAMES:
        await process_frame
    return game.world.counters() - before


func _ticking(owner: Node) -> int:
    var value := int(owner.is_processing() or owner.is_physics_processing())
    for child: Node in owner.find_children("*", "Node", true, false):
        value += int(child.is_processing() or child.is_physics_processing())
    return value


func _count_actors(owner: Node) -> int:
    var result := 0
    for child: Node in owner.find_children("*", "Node3D", true, false):
        result += int(child.get_script() == _boss_script and not child.is_queued_for_deletion())
    return result


func _visible_warning(encounter: Node) -> bool:
    return is_instance_valid(encounter.warning) and encounter.warning.is_visible_in_tree()


func _mesh_ids(owner: Node) -> Dictionary:
    var ids := {}
    for node: MeshInstance3D in owner.find_children("*", "MeshInstance3D", true, false):
        if node.mesh != null:
            ids[node.get_instance_id()] = node.mesh.get_instance_id()
    return ids


func _signal_counts(game: VitralFixture) -> Array[int]:
    return [game.world.block_changed.get_connections().size(), game.world.simulation_activated.get_connections().size(),
        game.world.simulation_deactivated.get_connections().size(), game.player.moved_cell.get_connections().size(),
        game.player.teleported.get_connections().size(), game.stats.died.get_connections().size()]
