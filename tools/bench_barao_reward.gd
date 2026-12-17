extends "res://tools/bench_vitral_reward.gd"
## Selo da Maré com os três selos anteriores no mesmo mundo descartável.
## Controladores, geração, inventário e manifesto v3/CBT1 reais; falhas
## selecionadas antes/depois do manifesto pelo fixture. Sem teste de FPS.
const Tide = preload("res://scripts/core/barao_reward.gd")
const Baron = preload("res://scripts/systems/barao_encounter.gd")
const MineReward = preload("res://scripts/core/brocaco_progress.gd")
const TIDE_FLAG := "barao_seal"
const MINE_KEY := "-2,2"
const LAKE_REGION := Vector2i(6, -1)
const SHORE := Vector3(824.5, 8.001, -41.5)
const WATER_CHUNKS := [Vector2i(51, -3), Vector2i(51, -4)]


class TideFixture extends PrismFixture:
    var barao_encounter: Node3D


func _run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME descartável sob /tmp, sem saves reais.")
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
        var game := _new_tide_world(fault)
        if not game.world_id.is_empty():
            await _test_tide(game, fault)
            game.save_manager.delete_world(game.world_id)
        game.queue_free()
        await process_frame
    node_added.disconnect(_trace_light)
    _check(_light_nodes_created == 0, "nenhuma luz 3D criada pelo selo")
    print("TIDE_REWARD_SUMMARY failures=", _failures)
    quit(int(_failures != 0))


func _new_tide_world(fault: int) -> TideFixture:
    var game := TideFixture.new()
    root.add_child(game)
    game.save_manager = root.get_node("SaveManager")
    game.world_id = game.save_manager.create_world("QA Maré %d" % fault, SEED, Ids.MODE_SURVIVAL, 2, 4)
    _check(not game.world_id.is_empty(), "cria mundo descartável")
    if game.world_id.is_empty():
        return game
    game.meta = game.save_manager.load_meta(game.world_id)
    game.world = _world_script.new()
    for node: Node in [game.world, game.player, game.stats, game.mobs]:
        game.add_child(node)
    var world := game.world
    world.set_process(false)
    world.generator = TerrainCounter.new(SEED, 1.0, false, 2, 1)
    world.seed_value = SEED
    world.cave_layout = 2
    world.light_level = 0.75
    world._solid_tbl = preload("res://scripts/voxel/block_database.gd").SOLID
    for region: Vector2i in [ROOTS, CRYSTAL_REGION, LAKE_REGION]:
        var center := Network.center(region.x, region.y, SEED)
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
    game.dona_brota_encounter = Encounter.new()
    game.vitral_encounter = Vitral.new()
    game.barao_encounter = Baron.new()
    for encounter: Node3D in [game.dona_brota_encounter, game.vitral_encounter, game.barao_encounter]:
        game.add_child(encounter)
        encounter.setup(game)
    return game


func _test_tide(game: TideFixture, fault: int) -> void:
    var world := game.world
    var tide := game.barao_encounter
    var above := SHORE + Vector3.UP * 64.0
    game.player.move(SHORE, true)
    await process_frame
    _check(not is_instance_valid(tide.reward_pedestal) and not is_instance_valid(tide.boss),
        "lago não vencido não oferece troféu nem invoca o Barão")
    var unwon_idle := await _idle(game)
    game.player.move(above, true)
    await process_frame

    game.meta["brocaco"] = {MINE_KEY: "pending"}
    game.meta["dona_brota"] = {"-2,3": true}
    game.meta["vitral"] = {"-4,3": true}
    game.meta["barao"] = {"6,-1": true}
    for name: String in [FLAG, PRISM_FLAG, TIDE_FLAG]:
        game.meta.erase(name)
    _check(game.save_manager.save_meta(game.world_id, game.meta), "instala vitórias antigas sem flags novas")
    var path: String = game.save_manager.world_path(game.world_id)
    var chunks_on_disk := {}
    for key: Vector2i in WATER_CHUNKS:
        _check(Storage.write_chunk(path, key.x, key.y, world.chunks[key].blocks),
            "grava chunk natural do lago no próprio mundo de teste")
        var raw := FileAccess.get_file_as_bytes(Storage.chunk_path(path, key.x, key.y))
        _check(raw.size() > 12 and raw.decode_u32(0) == Storage.MAGIC, "cabeçalho CBT1 do lago")
        chunks_on_disk[key] = raw
    _check(Tide.is_pending(game.meta, LAKE_REGION) and _old_pending(game),
        "quatro recompensas independentes: vitórias antigas abertas para coleta")
    var old_first := fault == 1
    if old_first:
        await _take_others(game)
        _check(Tide.is_pending(game.meta, LAKE_REGION), "três selos antigos não consomem a Maré")
        game.player.move(above, true)
        await process_frame

    var baseline_saves := game.save_attempts
    var plan: Dictionary = game.root_grotto.plan
    var water_before := _count_sources(world, plan)
    var points := _lake_light_points()
    var light_before := _lighting(world, points)
    var terrain_before := _terrain_hashes(world)
    var original_signals := _counts(game)
    var quiet_outside := await _idle(game)
    var costs: Array[int] = []
    var entry := Vector3i.ZERO
    for i in ENTRY_ROUNDS + 1:
        var reads: Vector3i = world.counters()
        var then := Time.get_ticks_usec()
        game.player.move(SHORE)
        var elapsed := Time.get_ticks_usec() - then
        if i == 0:
            entry = world.counters() - reads
        else:
            costs.append(elapsed)
            _check(entry == world.counters() - reads, "reentrada tem orçamento estável")
        if i < ENTRY_ROUNDS:
            var old: Node3D = tide.reward_pedestal
            game.player.move(above)
            await process_frame
            _check(not is_instance_valid(old) and tide.get_child_count() == 0,
                "sair descarta toda a apresentação pendente")
    await process_frame
    if not is_instance_valid(tide.reward_pedestal):
        _check(false, "vitória anterior do Barão não oferece recompensa")
        return
    var pedestal: Node3D = tide.reward_pedestal
    var focus := pedestal.global_position
    _check(tide.get_child_count() == 1 and tide.get_child(0) == pedestal and pedestal.get_child_count() == 3
        and pedestal.get_child(0) is MeshInstance3D and pedestal.get_child(1) is Sprite3D
        and pedestal.get_child(2) is Label3D and not is_instance_valid(tide.pedestal)
        and not is_instance_valid(tide.boss) and not tide.is_processing() and not tide.is_physics_processing(),
        "uma única apresentação com plinto, ícone e rótulo; sem encontro/tick")
    var pending_idle := await _idle(game)
    var before_move: Vector3i = world.counters()
    for i in 80:
        game.player.move(SHORE + Vector3(float(i & 1), 0.0, 0.0))
    var moving_reads: Vector3i = world.counters() - before_move
    _check(unwon_idle == Vector3i.ZERO and quiet_outside == Vector3i.ZERO and pending_idle == Vector3i.ZERO
        and moving_reads == Vector3i.ZERO and tide.reward_pedestal == pedestal,
        "zero leituras em repouso e ao mudar de célula; sem reconstrução")
    var ray := _ray_for(world, focus)
    tide.use_in_view(ray.eye, ray.aim, 4.0, {"dist": 0.04})
    _check(Tide.is_pending(game.meta, LAKE_REGION) and game.save_attempts == baseline_saves,
        "oclusão realista antes da mira impede coleta")
    var empty := _fill_inert_stone(game)
    tide.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    _check(Tide.is_pending(game.meta, LAKE_REGION) and tide.reward_pedestal == pedestal
        and game.save_attempts == baseline_saves and game.inventory.count_of(Ids.BARAO_SEAL) == 0,
        "bolsa cheia não consome a Maré")
    game.inventory.slots[empty] = null

    game.fail_at = fault
    var nested := {"count": 0, "joint": false, "independent": false}
    var listener := func() -> void:
        nested.count += 1
        if nested.count == 1:
            nested.joint = game.meta.get(TIDE_FLAG) == true and game.inventory.count_of(Ids.BARAO_SEAL) == 1
            nested.independent = _old_flags_match(game.meta, game.inventory, old_first)
            tide.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    game.inventory.changed.connect(listener)
    var before_use: Vector3i = world.counters()
    var accepted: bool = tide.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    var use_delta: Vector3i = world.counters() - before_use
    await process_frame
    await process_frame
    game.inventory.changed.disconnect(listener)
    _check(accepted and nested.count == 1 and nested.joint and nested.independent
        and game.inventory.count_of(Ids.BARAO_SEAL) == 1 and not is_instance_valid(tide.reward_pedestal)
        and tide.get_child_count() == 0, "reentrada observa um item/flag, sem tocar os troféus anteriores")
    _check(game.errors == 1 and game.save_attempts == baseline_saves + 1
        and _manifest_trophies(game, old_first, fault == 2),
        "falha antes/depois do manifesto conserva item e flag juntos, sem alterar os antigos")
    tide.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    _check(game.inventory.count_of(Ids.BARAO_SEAL) == 1 and game.save_attempts == baseline_saves + 1,
        "erro de save não rearma coleta")
    game.fail_at = 0
    _check(game.save_game() and _manifest_trophies(game, old_first, true)
        and game.save_attempts == baseline_saves + 2, "retry grava uma única Maré no mesmo manifesto v3/CBT1")
    game.meta = game.save_manager.load_meta(game.world_id)
    game.inventory.deserialize(game.meta.get("player", {}).get("inventory", []))
    game.player.move(above, true)
    await process_frame
    game.player.move(SHORE, true)
    await process_frame
    var claimed_idle := await _idle(game)
    _check(claimed_idle == Vector3i.ZERO and tide.get_child_count() == 0 and original_signals == _counts(game),
        "reentrada com manifesto reivindicado não retém nó/sinal/tick")
    if not old_first:
        _check(_old_pending(game), "Maré primeiro não consome os três outros")
        for i in Inventory.SIZE:
            var stack = game.inventory.slots[i]
            if stack != null and stack.id == Ids.STONE:
                game.inventory.slots[i] = null
        await _take_others(game)
    _check(_manifest_trophies(game, true, true), "mesmo mundo possui exatamente os quatro selos")
    for key: Vector2i in WATER_CHUNKS:
        var bytes := FileAccess.get_file_as_bytes(Storage.chunk_path(path, key.x, key.y))
        _check(bytes == chunks_on_disk[key] and Storage.read_chunk(path, key.x, key.y) == world.chunks[key].blocks,
            "bacia CBT1 byte-idêntica após coletas e retry")
    game.inventory.remove_item(Ids.BARAO_SEAL, 1)
    game.meta["barao"]["8,9"] = true
    _check(not Tide.is_pending(game.meta, LAKE_REGION) and not Tide.is_pending(game.meta, Vector2i(8, 9)),
        "trocar, perder ou vencer outro Barão não permite nova coleta natural mundial")
    var water_after := _count_sources(world, plan)
    var same_light := light_before == _lighting(world, points)
    var same_terrain := terrain_before == _terrain_hashes(world)
    var no_writes: bool = world.desired_writes == 0 and world.lighting_writes == 0
    _check(water_before == 62 and water_after == 62 and points.size() == 42 and same_light
        and same_terrain and no_writes and _light_nodes_created == 0,
        "62 fontes, voxels e luz dos mesmos 42 pontos do lago permanecem iguais")
    print("TIDE_REWARD fault=", fault, " old_first=", old_first, " focus=", focus,
        " samples=", ENTRY_ROUNDS, " entry_us_p50_p95=", _percentiles(costs),
        " entry_columns_voxels_queries=", entry, " use_columns_voxels_queries=", use_delta,
        " quiet_unwon/outside/pending/move/claimed=", [unwon_idle, quiet_outside, pending_idle, moving_reads, claimed_idle],
        " old_flags_unchanged=", nested.independent, " reentrant_calls=", nested.count,
        " water_sources=", [water_before, water_after], " same_light=", same_light)


func _fill_inert_stone(game: TideFixture) -> int:
    var free := -1
    for i in Inventory.SIZE:
        if game.inventory.slots[i] != null:
            continue
        if free == -1:
            free = i
        game.inventory.slots[i] = Stack.new(Ids.STONE, 64)
    return free


func _take_others(game: TideFixture) -> void:
    _check(MineReward.claim(game.meta, MINE_KEY, game.inventory, Ids.BROCACO_SEAL)
        and game.save_game(), "retira o Sino Partido pelo helper real da Mina")
    await _take_brota(game)
    game.player.move(CRYSTAL_FEET, true)
    await process_frame
    var vitral := game.vitral_encounter
    if not is_instance_valid(vitral.reward_pedestal):
        _check(false, "Prisma antigo deixou de ser elegível")
        return
    var ray := _ray_for(game.world, vitral.reward_pedestal.global_position)
    var clicked: bool = vitral.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    await process_frame
    await process_frame
    _check(clicked and _old_flags_match(game.meta, game.inventory, true), "três selos antigos coletáveis no mesmo mundo")


func _old_pending(game: TideFixture) -> bool:
    var mine_and_roots := MineReward.is_pending(game.meta, MINE_KEY) and Reward.is_pending(game.meta, ROOTS)
    return mine_and_roots and Prism.is_pending(game.meta, CRYSTAL_REGION)


func _old_flags_match(meta: Dictionary, inventory: Inventory, expected: bool) -> bool:
    var mine: Variant = meta.get("brocaco", {}).get(MINE_KEY)
    var states_ok: bool = mine == ("claimed" if expected else "pending")
    states_ok = states_ok and (meta.get(FLAG) == true) == expected and (meta.get(PRISM_FLAG) == true) == expected
    var all_counts_ok := inventory.count_of(Ids.BROCACO_SEAL) == int(expected)
    all_counts_ok = all_counts_ok and inventory.count_of(Ids.BROTA_SEAL) == int(expected)
    all_counts_ok = all_counts_ok and inventory.count_of(Ids.VITRAL_SEAL) == int(expected)
    return states_ok and all_counts_ok


func _manifest_trophies(game: TideFixture, old: bool, tide: bool) -> bool:
    var meta: Dictionary = game.save_manager.load_meta(game.world_id)
    var inventory := Inventory.new()
    inventory.deserialize(meta.get("player", {}).get("inventory", []))
    var valid_layout: bool = int(meta.get("version", 0)) == 3 and game.save_manager.chunk_format(meta) == 1
    valid_layout = valid_layout and meta.get("silent_lakes_layout") == 1
    var tide_ok: bool = (meta.get(TIDE_FLAG) == true) == tide and inventory.count_of(Ids.BARAO_SEAL) == int(tide)
    return valid_layout and _old_flags_match(meta, inventory, old) and tide_ok


func _lake_light_points() -> Array[Vector3i]:
    var out: Array[Vector3i] = [Vector3i(SHORE.floor()), Vector3i(824, 127, -46)]
    for z in range(-50, -42):
        for x in range(821, 826):
            out.append(Vector3i(x, 7, z))
    return out


func _count_sources(world: Node, plan: Dictionary) -> int:
    var sources := 0
    var low: Vector2i = plan.min_xz
    var high: Vector2i = plan.max_xz
    var top: int = plan.water_y
    for z in range(low.y, high.y + 1):
        for x in range(low.x, high.x + 1):
            for y in range(top - 1, top + 1):
                sources += int(world.get_block(x, y, z) == Ids.WATER)
    return sources
