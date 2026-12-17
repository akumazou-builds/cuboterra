extends "res://tools/bench_barao_reward.gd"
## Bancada de Magnetita no mesmo mundo que os outros quatro troféus.
## Controladores, terreno, inventário e manifesto v3/CBT1 reais. O erro
## antes/depois do manifesto é injetado pelo fixture em XDG descartável.
const Magnet = preload("res://scripts/core/ferrum_reward.gd")
const Ferrum = preload("res://scripts/systems/ferrum_encounter.gd")
const LakePlan = preload("res://scripts/voxel/silent_lake_plan.gd")
const MAGNET_FLAG := "ferrum_seal"
const IRON_CHUNKS := [Vector2i(-13, 35), Vector2i(-13, 36)]


class MagnetFixture extends TideFixture:
    var ferrum_encounter: Node3D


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
        var game := _new_magnet_world(fault)
        if not game.world_id.is_empty():
            await _test_magnet(game, fault)
            game.save_manager.delete_world(game.world_id)
        game.queue_free()
        await process_frame
    node_added.disconnect(_trace_light)
    _check(_light_nodes_created == 0, "nenhuma luz 3D nova no fluxo de coleta")
    print("MAGNET_REWARD_SUMMARY failures=", _failures)
    quit(int(_failures != 0))


func _new_magnet_world(fault: int) -> MagnetFixture:
    var game := MagnetFixture.new()
    root.add_child(game)
    game.save_manager = root.get_node("SaveManager")
    game.world_id = game.save_manager.create_world("QA Magnetita %d" % fault, SEED, Ids.MODE_SURVIVAL, 2, 4)
    _check(not game.world_id.is_empty(), "cria apenas mundo descartável de QA")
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
    for region: Vector2i in [ROOTS, CRYSTAL_REGION, LAKE_REGION, RUST]:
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
    game.ferrum_encounter = Ferrum.new()
    for encounter: Node3D in [game.dona_brota_encounter, game.vitral_encounter,
            game.barao_encounter, game.ferrum_encounter]:
        game.add_child(encounter)
        encounter.setup(game)
    return game


func _test_magnet(game: MagnetFixture, fault: int) -> void:
    var world := game.world
    var iron := game.ferrum_encounter
    var above := RUST_FEET + Vector3.UP * 64.0
    game.player.move(RUST_FEET, true)
    await process_frame
    _check(not is_instance_valid(iron.reward_pedestal) and not is_instance_valid(iron.boss),
        "não vencido não oferece selo nem invoca Ferrúm automaticamente")
    var unwon_idle := await _idle(game)
    game.player.move(above, true)
    await process_frame
    game.meta["brocaco"] = {MINE_KEY: "pending"}
    game.meta["dona_brota"] = {"-2,3": true}
    game.meta["vitral"] = {"-4,3": true}
    game.meta["barao"] = {"6,-1": true}
    game.meta["ferrum"] = {"-2,4": true}
    for name: String in [FLAG, PRISM_FLAG, TIDE_FLAG, MAGNET_FLAG]:
        game.meta.erase(name)
    _check(game.save_manager.save_meta(game.world_id, game.meta), "fixture de cinco vitórias sem flags novas")
    var folder: String = game.save_manager.world_path(game.world_id)
    var original_bytes := {}
    for key: Vector2i in IRON_CHUNKS:
        _check(Storage.write_chunk(folder, key.x, key.y, world.chunks[key].blocks),
            "grava chunk natural das Ferruginosas")
        var raw := FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y))
        _check(raw.size() > 12 and raw.decode_u32(0) == Storage.MAGIC, "chunk de referência em CBT1")
        original_bytes[key] = raw
    _check(Magnet.is_pending(game.meta, RUST) and _four_pending(game), "cinco vitórias elegíveis independentemente")
    var old_first := fault == 1
    if old_first:
        await _take_four(game)
        _check(Magnet.is_pending(game.meta, RUST), "quatro selos anteriores não consomem a Magnetita")
        game.player.move(above, true)
        await process_frame
    var saves_before := game.save_attempts
    var light_cells := _magnet_light_points()
    var original_light := _lighting(world, light_cells)
    var original_terrain := _terrain_hashes(world)
    var plan: Dictionary = LakePlan.plan(world.generator, LAKE_REGION)
    var original_sources := _count_sources(world, plan)
    var original_signals := _counts(game)
    var outside_idle := await _idle(game)
    var entry := Vector3i.ZERO
    var durations: Array[int] = []
    for i in ENTRY_ROUNDS + 1:
        var prior: Vector3i = world.counters()
        var start := Time.get_ticks_usec()
        game.player.move(RUST_FEET)
        var us := Time.get_ticks_usec() - start
        if i == 0:
            entry = world.counters() - prior
        else:
            durations.append(us)
            _check(world.counters() - prior == entry, "reentrada com custo estável")
        if i < ENTRY_ROUNDS:
            var old: Node3D = iron.reward_pedestal
            game.player.move(above)
            await process_frame
            _check(not is_instance_valid(old) and iron.get_child_count() == 0,
                "saída deixa zero nós da recompensa pendente")
    await process_frame
    if not is_instance_valid(iron.reward_pedestal):
        _check(false, "vitória antiga das Ferruginosas sem pedestal")
        return
    var pedestal: Node3D = iron.reward_pedestal
    var at := pedestal.global_position
    _check(iron.get_child_count() == 1 and iron.get_child(0) == pedestal and pedestal.get_child_count() == 3
        and pedestal.get_child(0) is MeshInstance3D and pedestal.get_child(1) is Sprite3D
        and pedestal.get_child(2) is Label3D and not is_instance_valid(iron.pedestal)
        and not is_instance_valid(iron.boss) and not iron.is_processing() and not iron.is_physics_processing(),
        "um pedestal com ícone/rótulo, nenhum ator ou tick no encontro")
    var pending_idle := await _idle(game)
    var before_moves: Vector3i = world.counters()
    for i in 80:
        game.player.move(RUST_FEET + Vector3(float(i & 1), 0.0, 0.0))
    var movement: Vector3i = world.counters() - before_moves
    _check(unwon_idle == Vector3i.ZERO and outside_idle == Vector3i.ZERO and pending_idle == Vector3i.ZERO
        and movement == Vector3i.ZERO and iron.reward_pedestal == pedestal,
        "parado ou mudando células vizinhas não consulta nem recria")
    var ray := _ray_for(world, at)
    iron.use_in_view(ray.eye, ray.aim, 4.0, {"dist": 0.04})
    _check(Magnet.is_pending(game.meta, RUST) and game.save_attempts == saves_before,
        "obstrução diante da recompensa impede coleta")
    var free := _fill_inert_stone(game)
    iron.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    _check(Magnet.is_pending(game.meta, RUST) and iron.reward_pedestal == pedestal
        and game.save_attempts == saves_before and game.inventory.count_of(Ids.FERRUM_SEAL) == 0,
        "inventário cheio não consome o troféu")
    game.inventory.slots[free] = null

    game.fail_at = fault
    var nested := {"count": 0, "joint": false, "independent": false}
    var listener := func() -> void:
        nested.count += 1
        if nested.count == 1:
            nested.joint = game.meta.get(MAGNET_FLAG) == true and game.inventory.count_of(Ids.FERRUM_SEAL) == 1
            nested.independent = _four_match(game.meta, game.inventory, old_first)
            iron.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    game.inventory.changed.connect(listener)
    var before_claim: Vector3i = world.counters()
    var accepted: bool = iron.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    var use_cost: Vector3i = world.counters() - before_claim
    await process_frame
    await process_frame
    game.inventory.changed.disconnect(listener)
    _check(accepted and nested.count == 1 and nested.joint and nested.independent
        and game.inventory.count_of(Ids.FERRUM_SEAL) == 1 and not is_instance_valid(iron.reward_pedestal)
        and iron.get_child_count() == 0, "clique reentrante concede só uma Magnetita e remove a apresentação")
    _check(game.errors == 1 and game.save_attempts == saves_before + 1
        and _manifest_mag(game, old_first, fault == 2),
        "falha antes/depois do manifesto não rasga item/flag nem muda os quatro anteriores")
    iron.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    _check(game.inventory.count_of(Ids.FERRUM_SEAL) == 1 and game.save_attempts == saves_before + 1,
        "falha não rearma a Magnetita durante a sessão")
    game.fail_at = 0
    _check(game.save_game() and _manifest_mag(game, old_first, true) and game.save_attempts == saves_before + 2,
        "retry no manifesto real v3/CBT1 conserva um único troféu")
    game.meta = game.save_manager.load_meta(game.world_id)
    game.inventory.deserialize(game.meta.get("player", {}).get("inventory", []))
    game.player.move(above, true)
    await process_frame
    game.player.move(RUST_FEET, true)
    await process_frame
    var claimed_idle := await _idle(game)
    _check(claimed_idle == Vector3i.ZERO and iron.get_child_count() == 0 and original_signals == _counts(game),
        "reentrada vencida/coletada não revive apresentação ou consultas")
    if not old_first:
        _check(_four_pending(game), "Magnetita primeiro não consome os quatro outros")
        for i in Inventory.SIZE:
            var stack = game.inventory.slots[i]
            if stack != null and stack.id == Ids.STONE:
                game.inventory.slots[i] = null
        await _take_four(game)
    _check(_manifest_mag(game, true, true), "todos os cinco selos/flags coexistem no mesmo mundo")
    for key: Vector2i in IRON_CHUNKS:
        var raw := FileAccess.get_file_as_bytes(Storage.chunk_path(folder, key.x, key.y))
        _check(raw == original_bytes[key] and Storage.read_chunk(folder, key.x, key.y) == world.chunks[key].blocks,
            "chunks CBT1 da galeria preservados byte a byte")
    game.inventory.remove_item(Ids.FERRUM_SEAL, 1)
    game.meta["ferrum"]["8,9"] = true
    _check(not Magnet.is_pending(game.meta, RUST) and not Magnet.is_pending(game.meta, Vector2i(8, 9)),
        "perder o troféu ou vencer outro Ferrúm não permite nova coleta natural mundial")
    var final_sources := _count_sources(world, plan)
    var light_unchanged := original_light == _lighting(world, light_cells)
    var terrain_unchanged := original_terrain == _terrain_hashes(world)
    var no_writes: bool = world.desired_writes == 0 and world.lighting_writes == 0
    _check(original_sources == 62 and final_sources == 62 and light_cells.size() == 42
        and light_unchanged and terrain_unchanged and no_writes and _light_nodes_created == 0,
        "voxels, 62 fontes e luz inteira/regra hostil em 42 pontos não mudam")
    print("MAGNET_REWARD fault=", fault, " old_first=", old_first, " focus=", at,
        " samples=", ENTRY_ROUNDS, " entry_p50_p95_us=", _percentiles(durations),
        " entry_columns_voxels_queries=", entry, " use_columns_voxels_queries=", use_cost,
        " quiet_unwon/outside/pending/move/claimed=", [unwon_idle, outside_idle, pending_idle, movement, claimed_idle],
        " prior_flags_unchanged=", nested.independent, " reentrant_calls=", nested.count,
        " water_sources=", [original_sources, final_sources], " same_light=", light_unchanged)


func _take_four(game: MagnetFixture) -> void:
    await _take_others(game)
    game.player.move(SHORE, true)
    await process_frame
    var tide := game.barao_encounter
    if not is_instance_valid(tide.reward_pedestal):
        _check(false, "a Maré ainda deve estar disponível")
        return
    var ray := _ray_for(game.world, tide.reward_pedestal.global_position)
    var collected: bool = tide.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    await process_frame
    await process_frame
    _check(collected and _four_match(game.meta, game.inventory, true), "quatro troféus antigos ainda podem ser coletados")


func _four_pending(game: MagnetFixture) -> bool:
    return _old_pending(game) and Tide.is_pending(game.meta, LAKE_REGION)


func _four_match(meta: Dictionary, inventory: Inventory, old: bool) -> bool:
    var tide_ok: bool = (meta.get(TIDE_FLAG) == true) == old and inventory.count_of(Ids.BARAO_SEAL) == int(old)
    return _old_flags_match(meta, inventory, old) and tide_ok


func _manifest_mag(game: MagnetFixture, old: bool, special: bool) -> bool:
    var meta: Dictionary = game.save_manager.load_meta(game.world_id)
    var inventory := Inventory.new()
    inventory.deserialize(meta.get("player", {}).get("inventory", []))
    var layout_ok: bool = int(meta.get("version", 0)) == 3 and game.save_manager.chunk_format(meta) == 1
    layout_ok = layout_ok and meta.get("silent_lakes_layout") == 1
    var magnet_ok: bool = (meta.get(MAGNET_FLAG) == true) == special
    magnet_ok = magnet_ok and inventory.count_of(Ids.FERRUM_SEAL) == int(special)
    return layout_ok and _four_match(meta, inventory, old) and magnet_ok


func _magnet_light_points() -> Array[Vector3i]:
    var out: Array[Vector3i] = [Vector3i(RUST_FEET.floor()), Vector3i(-197, 127, 574)]
    for z in range(569, 577):
        for x in range(-200, -195):
            out.append(Vector3i(x, 10, z))
    return out
