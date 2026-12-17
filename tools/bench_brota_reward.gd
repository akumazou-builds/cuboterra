extends "res://tools/bench_crystal_cathedral.gd"
## Selo da Dona Brota: mundo/chunks gerados, controlador e inventário reais.
## Simula falha antes/depois do manifesto, sem acessar mundos do usuário.
## Após importar, use XDG_DATA_HOME novo sob /tmp:
## godot --headless -s tools/bench_brota_reward.gd
const Inventory = preload("res://scripts/player/inventory.gd")
const Stack = preload("res://scripts/player/item_stack.gd")
const Ids = preload("res://scripts/core/ids.gd")
const Reward = preload("res://scripts/core/dona_brota_reward.gd")
const Encounter = preload("res://scripts/systems/dona_brota_encounter.gd")
const FLAG := "dona_brota_seal"
const REST_FRAMES := 60
const ENTRY_ROUNDS := 24


class StatsFixture extends Node:
    signal died
    var dead := false


class MobsFixture extends Node:
    var encounter_actor: Node3D


class RewardFixture extends Node3D:
    var world: Node
    var player := PlayerFixture.new()
    var stats := StatsFixture.new()
    var mobs := MobsFixture.new()
    var inventory := Inventory.new()
    var root_grotto: Node3D
    var dona_brota_encounter: Node3D
    var hud := self
    var meta := {}
    var started := true
    var creative := false
    var spectator := false
    var world_id := ""
    var save_manager: Node
    var save_attempts := 0
    var fail_at := 0
    var errors := 0
    var messages: Array[String] = []

    func add_message(line: String) -> void:
        messages.append(line)

    func count_event(_name: String) -> void:
        pass

    func save_game() -> bool:
        save_attempts += 1
        # Mesmo snapshot conjunto de GameWorld.save_game: o manifesto
        # leva a flag e o inventário antes de gravar chunks e entidades.
        meta["player"] = {"inventory": inventory.serialize()}
        if fail_at == 1:
            errors += 1
            return false
        if not save_manager.save_meta(world_id, meta):
            errors += 1
            return false
        if fail_at == 2: # O manifesto já foi gravado; simula falha em entidades/chunks.
            errors += 1
            return false
        return true


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use um XDG_DATA_HOME descartável sob /tmp; nunca use saves reais.")
        quit(1)
        return
    root.get_node("Sfx").stop_playback()
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD
    if _world_script.reload() != OK:
        quit(1)
        return
    node_added.connect(_trace_light)
    for fault: int in [1, 2]:
        var game := _fixture(fault)
        if not game.world_id.is_empty():
            await _scenario(game, fault)
            game.save_manager.delete_world(game.world_id)
        game.queue_free()
        await process_frame
    node_added.disconnect(_trace_light)
    _check(_light_nodes_created == 0, "nenhum Light3D transitório")
    print("BROTA_REWARD_SUMMARY failures=", _failures)
    quit(int(_failures != 0))


func _fixture(fault: int) -> RewardFixture:
    var game := RewardFixture.new()
    root.add_child(game)
    game.save_manager = root.get_node("SaveManager")
    game.world_id = game.save_manager.create_world("QA selo Brota %d" % fault, SEED, Ids.MODE_SURVIVAL, 2, 4)
    _check(not game.world_id.is_empty(), "cria apenas mundo descartável")
    if game.world_id.is_empty():
        return game
    game.meta = game.save_manager.load_meta(game.world_id)
    game.world = _world_script.new()
    for node: Node in [game.world, game.player, game.stats, game.mobs]:
        game.add_child(node)
    var world := game.world
    world.set_process(false)
    world.generator = TerrainCounter.new(SEED, 1.0, false, 2)
    world.seed_value = SEED
    world.cave_layout = 2
    world.light_level = 0.75
    world._solid_tbl = preload("res://scripts/voxel/block_database.gd").SOLID
    var center := Network.center(ROOTS.x, ROOTS.y, SEED)
    for x in range((center.x - 18) >> 4, ((center.x + 18) >> 4) + 1):
        for z in range((center.z - 18) >> 4, ((center.z + 18) >> 4) + 1):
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
    game.dona_brota_encounter = Encounter.new()
    game.add_child(game.dona_brota_encounter)
    game.dona_brota_encounter.setup(game)
    return game


func _scenario(game: RewardFixture, fault: int) -> void:
    var world := game.world
    var encounter := game.dona_brota_encounter
    var above := ROOTS_FEET + Vector3.UP * 64.0
    game.player.move(ROOTS_FEET, true)
    await process_frame
    _check(not is_instance_valid(encounter.reward_pedestal) and not is_instance_valid(encounter.boss),
        "não há selo antes da vitória")
    var unwon_idle := await _idle(game)
    _check(unwon_idle == Vector3i.ZERO, "não vencido sem consultas em repouso")
    game.player.move(above, true)
    await process_frame
    # Manifesto antigo legítimo: vitória, sem inventário premiado e sem flag.
    game.meta["dona_brota"] = {"-2,3": true}
    game.meta.erase(FLAG)
    _check(game.save_manager.save_meta(game.world_id, game.meta), "grava fixture da vitória anterior sem flag")
    game.meta = game.save_manager.load_meta(game.world_id)
    _check(Reward.is_pending(game.meta, ROOTS), "vitória antiga permanece elegível")
    var above_idle := await _idle(game)
    var points := _light_points(world, game.root_grotto.plan, Vector3i(ROOTS_FEET.floor()))
    var light_before := _lighting(world, points)
    var terrain_before := _terrain_hashes(world)
    var old_signals := _counts(game)
    var times: Array[int] = []
    var entry := Vector3i.ZERO
    for i in ENTRY_ROUNDS + 1:
        var before: Vector3i = world.counters()
        var t := Time.get_ticks_usec()
        game.player.move(ROOTS_FEET)
        var elapsed := Time.get_ticks_usec() - t
        if i == 0:
            entry = world.counters() - before
        else:
            times.append(elapsed)
            _check(entry == world.counters() - before, "entrada pendente com orçamento reproduzível")
        if i < ENTRY_ROUNDS:
            var previous: Node3D = encounter.reward_pedestal
            game.player.move(above)
            await process_frame
            _check(not is_instance_valid(previous) and encounter.get_child_count() == 0,
                "sair sem coletar descarta o único pedestal")
    await process_frame
    if not is_instance_valid(encounter.reward_pedestal):
        _check(false, "vitória antiga na Gruta de referência não recebeu pedestal")
        return
    var pedestal: Node3D = encounter.reward_pedestal
    var initial_focus := pedestal.global_position
    _check(encounter.get_child_count() == 1 and encounter.get_child(0) == pedestal
        and not is_instance_valid(encounter.marker) and not is_instance_valid(encounter.boss)
        and not encounter.is_processing() and not encounter.is_physics_processing(),
        "vitória pendente só tem um pedestal, sem foco/chefe/tick")
    var pending_idle := await _idle(game)
    var before_moves: Vector3i = world.counters()
    for i in 80:
        game.player.move(ROOTS_FEET + Vector3(float(i & 1) * 0.2, 0.0, 0.0))
    var pending_move: Vector3i = world.counters() - before_moves
    _check(pedestal == encounter.reward_pedestal and pending_idle == Vector3i.ZERO
        and pending_move == Vector3i.ZERO and above_idle == Vector3i.ZERO,
        "pedestal pendente não aloca nem verifica nada em repouso ou movimento local")
    var eye := initial_focus + Vector3(0.7, 0.55, 0.9)
    var aim := eye.direction_to(initial_focus + Vector3.UP * 0.22)
    var target: Dictionary = world.raycast(eye, aim, 4.0)
    encounter.use_in_view(eye, aim, 4.0, {"dist": 0.05})
    _check(is_instance_valid(encounter.reward_pedestal) and not game.meta.has(FLAG) and game.save_attempts == 0,
        "oclusão antes do selo bloqueia coleta pela mira")
    for i in Inventory.SIZE:
        game.inventory.slots[i] = Stack.new(Ids.STONE, 64)
    encounter.use_in_view(eye, aim, 4.0, target)
    _check(game.inventory.count_of(Ids.BROTA_SEAL) == 0 and Reward.is_pending(game.meta, ROOTS)
        and encounter.reward_pedestal == pedestal and game.save_attempts == 0,
        "inventário cheio não remove nem consome a recompensa")
    game.inventory.slots[0] = null
    game.fail_at = fault
    var nested := {"changed": 0, "observed_flag": false, "observed_item": false}
    var listener := func() -> void:
        nested.changed += 1
        if nested.changed == 1:
            nested.observed_flag = game.meta.get(FLAG) == true
            nested.observed_item = game.inventory.count_of(Ids.BROTA_SEAL) == 1
            encounter.use_in_view(eye, aim, 4.0, target)
    game.inventory.changed.connect(listener)
    var before_use: Vector3i = world.counters()
    var accepted: bool = encounter.use_in_view(eye, aim, 4.0, target)
    var use_delta: Vector3i = world.counters() - before_use
    await process_frame
    await process_frame
    game.inventory.changed.disconnect(listener)
    _check(accepted and nested.changed == 1 and nested.observed_flag and nested.observed_item
        and game.inventory.count_of(Ids.BROTA_SEAL) == 1 and game.meta.get(FLAG) == true
        and not is_instance_valid(encounter.reward_pedestal) and encounter.get_child_count() == 0,
        "coleta real e tentativa reentrante produzem um só item e removem pedestal")
    _check(game.save_attempts == 1 and game.errors == 1, "uma só tentativa de salvar em falha simulada")
    var snapshot_on_error: Dictionary = game.save_manager.load_meta(game.world_id)
    _check(_disk_matches(snapshot_on_error, fault == 2),
        "falha %s manifesto mantém flag+item juntos" % ("após" if fault == 2 else "antes do"))
    encounter.use_in_view(eye, aim, 4.0, target)
    _check(game.inventory.count_of(Ids.BROTA_SEAL) == 1 and not Reward.is_pending(game.meta, ROOTS)
        and game.save_attempts == 1, "falha não rearma coleta")
    game.fail_at = 0
    _check(game.save_game() and game.save_attempts == 2, "retry normal grava snapshot conjunto")
    game.meta = game.save_manager.load_meta(game.world_id)
    _check(_disk_matches(game.meta, true), "retry e reabertura guardam exatamente um selo")
    game.inventory.deserialize(game.meta.get("player", {}).get("inventory", []))
    game.player.move(above, true)
    await process_frame
    game.player.move(ROOTS_FEET, true)
    await process_frame
    var claimed_idle := await _idle(game)
    _check(claimed_idle == Vector3i.ZERO and not is_instance_valid(encounter.reward_pedestal)
        and encounter.get_child_count() == 0 and old_signals == _counts(game),
        "depois de coletar não volta pedestal/tick/sinal extra")
    # Perder, largar ou mover o item não reabre a concessão natural.
    game.inventory.remove_item(Ids.BROTA_SEAL, 1)
    game.meta["dona_brota"]["7,8"] = true
    _check(not Reward.is_pending(game.meta, ROOTS) and not Reward.is_pending(game.meta, Vector2i(7, 8)),
        "uma coleta por mundo mesmo sem item na bolsa ou com vitória em outra gruta")
    var unmodified: bool = light_before == _lighting(world, points) and terrain_before == _terrain_hashes(world)         and world.desired_writes == 0 and world.lighting_writes == 0 and _light_nodes_created == 0
    _check(unmodified, "terreno, emissores e integer de luz invariáveis")
    print("BROTA_REWARD fault=", fault, " focus=", initial_focus, " samples=", ENTRY_ROUNDS,
        " entry_p50_p95_us=", _percentiles(times), " entry_columns_voxels_queries=", entry,
        " use_columns_voxels_queries=", use_delta, " unwon_idle=", unwon_idle, " above_idle=", above_idle,
        " pending_idle=", pending_idle, " pending_moves=", pending_move, " claimed_idle=", claimed_idle,
        " reentrant_events=", nested.changed, " save_attempts=", game.save_attempts,
        " integer_light_samples=", points.size(), " unmodified=", unmodified)


func _disk_matches(meta: Dictionary, claimed: bool) -> bool:
    var inventory := Inventory.new()
    inventory.deserialize(meta.get("player", {}).get("inventory", []))
    return not meta.is_empty() and (meta.get(FLAG) == true) == claimed         and inventory.count_of(Ids.BROTA_SEAL) == int(claimed)


func _idle(game: RewardFixture) -> Vector3i:
    var beginning: Vector3i = game.world.counters()
    for _i in REST_FRAMES:
        await process_frame
    return game.world.counters() - beginning


func _counts(game: RewardFixture) -> Array[int]:
    return [game.world.block_changed.get_connections().size(), game.world.simulation_activated.get_connections().size(),
        game.world.simulation_deactivated.get_connections().size(), game.player.moved_cell.get_connections().size(),
        game.player.teleported.get_connections().size()]
