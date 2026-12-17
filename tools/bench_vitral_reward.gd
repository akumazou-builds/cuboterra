extends "res://tools/bench_brota_reward.gd"
## Selo do Prisma: duas ordens de coleta no MESMO mundo padrão produzido
## pelo SaveManager. Chunks/encounters/inventário reais; posições de QA.
## Só execute com XDG_DATA_HOME descartável sob /tmp; não mede FPS.
const Prism = preload("res://scripts/core/vitral_reward.gd")
const Vitral = preload("res://scripts/systems/vitral_encounter.gd")
const Storage = preload("res://scripts/voxel/chunk_storage.gd")
const PRISM_FLAG := "vitral_seal"
const PRISM_ROUNDS := 24


class PrismFixture extends RewardFixture:
    var vitral_encounter: Node3D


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
        var game := _new_prism_world(fault)
        if not game.world_id.is_empty():
            await _test_prism(game, fault)
            game.save_manager.delete_world(game.world_id)
        game.queue_free()
        await process_frame
    node_added.disconnect(_trace_light)
    _check(_light_nodes_created == 0, "nenhuma Light3D nova")
    print("VITRAL_REWARD_SUMMARY failures=", _failures)
    quit(int(_failures != 0))


func _new_prism_world(fault: int) -> PrismFixture:
    var game := PrismFixture.new()
    root.add_child(game)
    game.save_manager = root.get_node("SaveManager")
    game.world_id = game.save_manager.create_world("QA Prisma %d" % fault, SEED, Ids.MODE_SURVIVAL, 2, 4)
    _check(not game.world_id.is_empty(), "cria mundo de QA")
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
    for region: Vector2i in [ROOTS, CRYSTAL_REGION]:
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
    game.add_child(game.dona_brota_encounter)
    game.dona_brota_encounter.setup(game)
    game.vitral_encounter = Vitral.new()
    game.add_child(game.vitral_encounter)
    game.vitral_encounter.setup(game)
    return game


func _test_prism(game: PrismFixture, fault: int) -> void:
    var world := game.world
    var vitral := game.vitral_encounter
    var brota := game.dona_brota_encounter
    var above := CRYSTAL_FEET + Vector3.UP * 64.0
    game.player.move(CRYSTAL_FEET, true)
    await process_frame
    _check(not is_instance_valid(vitral.reward_pedestal) and not is_instance_valid(vitral.boss),
        "antes da vitória a Catedral não oferece Prisma nem invoca chefe")
    var unwon_idle := await _idle(game)
    _check(unwon_idle == Vector3i.ZERO, "Catedral não vencida sem leituras em repouso")
    game.player.move(above, true)
    await process_frame

    # Dois duelos vencidos em um manifesto anterior que não conhecia as flags.
    game.meta["vitral"] = {"-4,3": true}
    game.meta["dona_brota"] = {"-2,3": true}
    game.meta.erase(PRISM_FLAG)
    game.meta.erase(FLAG)
    var sample_key := Vector2i(floori(CRYSTAL_FEET.x / 16.0), floori(CRYSTAL_FEET.z / 16.0))
    var sample_dir: String = game.save_manager.world_path(game.world_id)
    var sample_path := Storage.chunk_path(sample_dir, sample_key.x, sample_key.y)
    var sample_blocks: PackedByteArray = world.chunks[sample_key].blocks
    _check(game.save_manager.save_meta(game.world_id, game.meta)
        and Storage.write_chunk(sample_dir, sample_key.x, sample_key.y, sample_blocks),
        "fixture antiga grava manifesto e um chunk CBT1 real de terreno natural")
    var saved_chunk := FileAccess.get_file_as_bytes(sample_path)
    _check(saved_chunk.size() > 12 and saved_chunk.decode_u32(0) == Storage.MAGIC,
        "chunk da Catedral usa o cabeçalho CBT1")
    game.meta = game.save_manager.load_meta(game.world_id)
    _check(Reward.is_pending(game.meta, ROOTS) and Prism.is_pending(game.meta, CRYSTAL_REGION),
        "vitórias anteriores sem flags deixam os dois selos pendentes")

    var brota_first := fault == 1
    if brota_first:
        await _take_brota(game)
        _check(game.meta.get(FLAG) == true and not game.meta.has(PRISM_FLAG)
            and Prism.is_pending(game.meta, CRYSTAL_REGION), "selo de Brota não consome o Prisma")
        game.player.move(above, true)
        await process_frame
    var original_attempts := game.save_attempts
    var points := _light_points(world, game.root_grotto.plan, Vector3i(CRYSTAL_FEET.floor()))
    var light_before := _lighting(world, points)
    var terrain_before := _terrain_hashes(world)
    var old_signals := _counts(game)
    var above_idle := await _idle(game)
    var entry := Vector3i.ZERO
    var elapsed: Array[int] = []
    for i in PRISM_ROUNDS + 1:
        var before: Vector3i = world.counters()
        var start := Time.get_ticks_usec()
        game.player.move(CRYSTAL_FEET)
        var sample := Time.get_ticks_usec() - start
        if i == 0:
            entry = world.counters() - before
        else:
            elapsed.append(sample)
            _check(entry == world.counters() - before, "reentrada da Catedral tem custo previsível")
        if i < PRISM_ROUNDS:
            var old: Node3D = vitral.reward_pedestal
            game.player.move(above)
            await process_frame
            _check(not is_instance_valid(old) and vitral.get_child_count() == 0,
                "sair remove o pedestal do Prisma")
    await process_frame
    if not is_instance_valid(vitral.reward_pedestal):
        _check(false, "recompensa pendente precisa de pedestal na Catedral de referência")
        return
    var pedestal: Node3D = vitral.reward_pedestal
    var focus := pedestal.global_position
    _check(vitral.get_child_count() == 1 and vitral.get_child(0) == pedestal
        and not is_instance_valid(vitral.pedestal) and not is_instance_valid(vitral.boss)
        and pedestal.get_child_count() == 3 and pedestal.get_child(0) is MeshInstance3D
        and pedestal.get_child(1) is Sprite3D and pedestal.get_child(2) is Label3D
        and not is_instance_valid(brota.reward_pedestal) and not vitral.is_processing()
        and not vitral.is_physics_processing(), "só o pedestal do Prisma, sem duplicar tema ou ativar luta")
    var pending_idle := await _idle(game)
    var moved_from: Vector3i = world.counters()
    for i in 80:
        game.player.move(CRYSTAL_FEET + Vector3(float(i & 1) * 0.2, 0.0, 0.0))
    var moves: Vector3i = world.counters() - moved_from
    _check(above_idle == Vector3i.ZERO and pending_idle == Vector3i.ZERO and moves == Vector3i.ZERO
        and vitral.reward_pedestal == pedestal, "sem leituras em repouso nem reconstrução por passos locais")
    var ray := _ray_for(world, focus)
    vitral.use_in_view(ray.eye, ray.aim, 4.0, {"dist": 0.05})
    _check(not game.meta.has(PRISM_FLAG) and game.save_attempts == original_attempts,
        "parede diante do pedestal bloqueia uso")

    var first_free := -1
    for slot in Inventory.SIZE:
        var stack = game.inventory.slots[slot]
        if stack != null:
            continue # Preserva o selo da Dona Brota se já foi coletado.
        if first_free < 0:
            first_free = slot
        game.inventory.slots[slot] = Stack.new(Ids.STONE, 64)
    vitral.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    _check(Prism.is_pending(game.meta, CRYSTAL_REGION) and vitral.reward_pedestal == pedestal
        and game.save_attempts == original_attempts and game.inventory.count_of(Ids.VITRAL_SEAL) == 0,
        "mochila cheia preserva a coleta pendente")
    game.inventory.slots[first_free] = null
    game.fail_at = fault
    var nested := {"count": 0, "joint": false}
    var listener := func() -> void:
        nested.count += 1
        if nested.count == 1:
            nested.joint = game.meta.get(PRISM_FLAG) == true and game.inventory.count_of(Ids.VITRAL_SEAL) == 1
            vitral.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    game.inventory.changed.connect(listener)
    var before_use: Vector3i = world.counters()
    var accepted: bool = vitral.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    var use_delta: Vector3i = world.counters() - before_use
    await process_frame
    await process_frame
    game.inventory.changed.disconnect(listener)
    _check(accepted and nested.count == 1 and nested.joint
        and game.inventory.count_of(Ids.VITRAL_SEAL) == 1 and game.meta.get(PRISM_FLAG) == true
        and not is_instance_valid(vitral.reward_pedestal) and vitral.get_child_count() == 0,
        "coleta reentrante entrega um Prisma, marca a flag e remove os nós")
    _check(game.save_attempts == original_attempts + 1 and game.errors == 1,
        "só uma tentativa de save do Prisma durante falha simulada")
    _check(_manifest_pair(game, brota_first, fault == 2),
        "selo e flag ficam juntos no manifesto mesmo quando o save falha")
    vitral.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    _check(game.inventory.count_of(Ids.VITRAL_SEAL) == 1 and game.save_attempts == original_attempts + 1,
        "falha não rearma o Prisma na sessão")
    game.fail_at = 0
    var retry_ok: bool = game.save_game() and game.save_attempts == original_attempts + 2
    _check(retry_ok and _manifest_pair(game, brota_first, true),
        "retry real do manifesto conserva um Prisma e não muda o selo da Brota")
    game.meta = game.save_manager.load_meta(game.world_id)
    game.inventory.deserialize(game.meta.get("player", {}).get("inventory", []))

    game.player.move(above, true)
    await process_frame
    game.player.move(CRYSTAL_FEET, true)
    await process_frame
    var claimed_idle := await _idle(game)
    _check(claimed_idle == Vector3i.ZERO and vitral.get_child_count() == 0 and old_signals == _counts(game),
        "Prisma reivindicado sem pedestal, callbacks novos ou leituras em repouso")
    if not brota_first:
        _check(Reward.is_pending(game.meta, ROOTS), "coletar o Prisma antes não consome o selo da Brota")
        for slot in Inventory.SIZE:
            var stack = game.inventory.slots[slot]
            if stack != null and stack.id == Ids.STONE:
                game.inventory.slots[slot] = null
                break
        await _take_brota(game)
    _check(_manifest_pair(game, true, true) and FileAccess.get_file_as_bytes(sample_path) == saved_chunk
        and Storage.read_chunk(sample_dir, sample_key.x, sample_key.y) == sample_blocks,
        "mesmo mundo v3/CBT1 reabre os dois selos sem alterar o chunk existente")
    game.inventory.remove_item(Ids.VITRAL_SEAL, 1)
    game.meta["vitral"]["8,9"] = true
    _check(not Prism.is_pending(game.meta, CRYSTAL_REGION) and not Prism.is_pending(game.meta, Vector2i(8, 9)),
        "largar o Prisma ou vencer outro Vitral não permite nova recompensa natural")
    var same_light := light_before == _lighting(world, points)
    var same_terrain := terrain_before == _terrain_hashes(world)
    var no_writes: bool = world.desired_writes == 0 and world.lighting_writes == 0
    var unmodified := same_light and same_terrain and no_writes and _light_nodes_created == 0
    _check(unmodified, "terreno, tochas e luz inteira não mudam")
    print("VITRAL_REWARD fault=", fault, " brota_first=", brota_first, " focus=", focus,
        " samples=", PRISM_ROUNDS, " entry_p50_p95_us=", _percentiles(elapsed),
        " entry_columns_voxels_queries=", entry, " use_columns_voxels_queries=", use_delta,
        " unwon_idle=", unwon_idle, " above_idle=", above_idle, " pending_idle=", pending_idle,
        " local_moves=", moves, " claimed_idle=", claimed_idle, " reentrant_events=", nested.count,
        " integer_light_samples=", points.size(), " same_integer_light=", unmodified)


func _take_brota(game: PrismFixture) -> void:
    game.player.move(ROOTS_FEET, true)
    await process_frame
    var brota := game.dona_brota_encounter
    if not is_instance_valid(brota.reward_pedestal):
        _check(false, "recompensa da Dona Brota ainda deve estar disponível")
        return
    var ray := _ray_for(game.world, brota.reward_pedestal.global_position)
    var accepted: bool = brota.use_in_view(ray.eye, ray.aim, 4.0, ray.target)
    await process_frame
    await process_frame
    _check(accepted and game.inventory.count_of(Ids.BROTA_SEAL) == 1 and game.meta.get(FLAG) == true
        and not is_instance_valid(brota.reward_pedestal), "outro pedestal ainda concede um selo de Brota")


func _ray_for(world: Node, focus: Vector3) -> Dictionary:
    var eye := focus + Vector3(0.7, 0.55, 0.9)
    var aim := eye.direction_to(focus + Vector3.UP * 0.22)
    return {"eye": eye, "aim": aim, "target": world.raycast(eye, aim, 4.0)}


func _manifest_pair(game: PrismFixture, brota: bool, vitral: bool) -> bool:
    var snapshot: Dictionary = game.save_manager.load_meta(game.world_id)
    var inventory := Inventory.new()
    inventory.deserialize(snapshot.get("player", {}).get("inventory", []))
    var format_ok: bool = int(snapshot.get("version", 0)) == 3 and game.save_manager.chunk_format(snapshot) == 1
    var root_ok: bool = (snapshot.get(FLAG) == true) == brota and inventory.count_of(Ids.BROTA_SEAL) == int(brota)
    var prism_ok: bool = (snapshot.get(PRISM_FLAG) == true) == vitral
    prism_ok = prism_ok and inventory.count_of(Ids.VITRAL_SEAL) == int(vitral)
    return format_ok and root_ok and prism_ok
