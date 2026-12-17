extends "res://tools/bench_vitral_reward.gd"
## Jardim Petrificado e ritual Odran em chunks naturais, v3/CBT1 descartável.
## Perfil XDG_DATA_HOME=/tmp/novo XDG_CONFIG_HOME=/tmp/novo requerido.
## Godot 4.7.2 --headless --fixed-fps 60 -s tools/bench_odran_gate.gd
## CPU de eventos somente (não FPS, GPU, HD ou fase de luta inexistente).
const ODRAN_SYSTEM := "res://scripts/systems/odran_ritual.gd"
const GARDEN := Vector2i(0, 1)
const GARDEN_FEET := Vector3(39.5, 15.001, 202.5)
const GARDEN_STEP := Vector3.RIGHT
const ALL_SEALS := [Ids.BROCACO_SEAL, Ids.BROTA_SEAL, Ids.VITRAL_SEAL,
    Ids.BARAO_SEAL, Ids.FERRUM_SEAL, Ids.ARDELUME_SEAL]
const ALL_BITS := 63
const LEGACY_MASK := 55 # 0b110111: pré-Lagos não tem a Maré (bit 3).
const GARDEN_ROUNDS := 32
const LakePlan = preload("res://scripts/voxel/silent_lake_plan.gd")
const GardenBody = preload("res://scripts/voxel/voxel_body.gd")
const ChunkStorage = preload("res://scripts/voxel/chunk_storage.gd")

var _effects := 0


class OdranFixture extends RewardFixture:
    var odran_ritual: Node3D


func _run() -> void:
    var path := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not path.begins_with("/tmp/") or not user.begins_with(path.trim_suffix("/") + "/"):
        push_error("Use um XDG_DATA_HOME descartável sob /tmp")
        quit(1)
        return
    root.get_node("Sfx").stop_playback()
    _world_script = GDScript.new()
    _world_script.source_code = INSTRUMENTED_WORLD
    if _world_script.reload() != OK:
        quit(1)
        return
    node_added.connect(_trace_garden)
    for legacy: bool in [false, true]:
        var game := _garden_world(legacy)
        if is_instance_valid(game.odran_ritual):
            await _garden_and_ritual(game, legacy)
        if not game.world_id.is_empty():
            game.save_manager.delete_world(game.world_id)
        game.queue_free()
        await process_frame
    node_added.disconnect(_trace_garden)
    _check(_light_nodes_created == 0 and _effects == 0, "O Jardim e ritual não instalam luz, timer/partícula")
    print("ODRAN_GATE_SUMMARY lights=", _light_nodes_created, " effects=", _effects, " failures=", _failures)
    quit(int(_failures != 0))


func _trace_garden(node: Node) -> void:
    _trace_light(node)
    if node is Timer or node is GPUParticles3D or node is CPUParticles3D:
        _effects += 1


func _garden_world(legacy: bool) -> OdranFixture:
    var game := OdranFixture.new()
    root.add_child(game)
    game.save_manager = root.get_node("SaveManager")
    game.world_id = game.save_manager.create_world("QA Odran %s" % str(legacy), SEED, Ids.MODE_SURVIVAL, 2, 4)
    if game.world_id.is_empty():
        _check(false, "Mundo descartável de referência não foi gravado")
        return game
    game.meta = game.save_manager.load_meta(game.world_id)
    if legacy:
        game.meta.erase("silent_lakes_layout")
    _apply_seals(game, LEGACY_MASK if legacy else 0, true)
    game.meta["player"] = {"inventory": game.inventory.serialize()}
    _check(game.save_manager.save_meta(game.world_id, game.meta), "Snapshot v3 descartável gravado")
    game.meta = game.save_manager.load_meta(game.world_id)
    var lake_mode := int(game.meta.get("silent_lakes_layout", 0))
    game.world = _world_script.new()
    for node: Node in [game.world, game.player, game.stats, game.mobs]:
        game.add_child(node)
    var world := game.world
    world.set_process(false)
    world.seed_value = SEED
    world.cave_layout = 2
    world.generator = TerrainCounter.new(SEED, 1.0, false, 2, lake_mode)
    world.light_level = 0.75
    world._solid_tbl = preload("res://scripts/voxel/block_database.gd").SOLID
    var center := Network.center(GARDEN.x, GARDEN.y, SEED)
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
    var source: Script = load(ODRAN_SYSTEM)
    if source == null or not source.can_instantiate():
        _check(false, "Controlador Odran precisa estar integrado")
        return game
    game.odran_ritual = source.new()
    game.add_child(game.odran_ritual)
    game.odran_ritual.setup(game)
    return game


func _apply_seals(game: OdranFixture, mask: int, fixture_flags: bool) -> void:
    # Simula a bolsa legítima após cada combinação de recompensas; não toca saves externos.
    if fixture_flags:
        game.meta["brocaco"] = {"-2,2": "claimed"} if mask & 1 else {}
    var fields := ["", "dona_brota_seal", "vitral_seal", "barao_seal", "ferrum_seal", "ardelume_seal"]
    var regions := ["", "-2,3", "-4,3", "6,-1", "-2,4", "-1,4"]
    var prefixes := ["", "dona_brota", "vitral", "barao", "ferrum", "ardelume"]
    for i in ALL_SEALS.size():
        var id: int = ALL_SEALS[i]
        var want := (mask & (1 << i)) != 0
        if fixture_flags and i > 0:
            if want:
                game.meta[fields[i]] = true
                game.meta[prefixes[i]] = {regions[i]: true}
            else:
                game.meta.erase(fields[i])
                game.meta.erase(prefixes[i])
        var held := game.inventory.count_of(id)
        if want and held == 0:
            _check(game.inventory.add_item(id, 1) == 0, "Fixture deve ter espaço para seis selos")
        elif not want and held > 0:
            _check(game.inventory.remove_item(id, 1), "A fixture precisa remover exatamente um selo")


func _profile_flags(game: OdranFixture) -> Array[int]:
    var signal_counts := _counts(game)
    signal_counts.append(game.inventory.changed.get_connections().size())
    return signal_counts


func _light_in_garden(plan: Dictionary, feet: Vector3) -> Array[Vector3i]:
    var p := Vector3i(feet.floor())
    var cells: Array[Vector3i] = [p, Vector3i(p.x, 127, p.z)]
    for site: Variant in plan.get("candidates", []):
        var at: Vector3i = site.cell if site is Dictionary else site
        for offset: int in [-1, 0, 1, 2]:
            var local := at + Vector3i.UP * offset
            if local not in cells and cells.size() < 42:
                cells.append(local)
    for x in range(-4, 5):
        for z in range(-4, 5):
            var at := p + Vector3i(x, 0, z)
            if at not in cells and cells.size() < 42:
                cells.append(at)
    return cells


func _save_snapshots(game: OdranFixture) -> Array[PackedByteArray]:
    var folder: String = game.save_manager.world_path(game.world_id)
    return [FileAccess.get_file_as_bytes(folder.path_join("world.json")),
        FileAccess.get_file_as_bytes(folder.path_join("world.json.bak"))]


func _snapshot_garden_chunks(game: OdranFixture) -> Dictionary:
    var center: Vector3i = game.root_grotto.plan.center
    var folder: String = game.save_manager.world_path(game.world_id)
    var saved := {}
    for key: Vector2i in [Vector2i(center.x >> 4, center.z >> 4),
            Vector2i((center.x + 16) >> 4, center.z >> 4)]:
        var data: PackedByteArray = game.world.chunks[key].blocks
        _check(ChunkStorage.write_chunk(folder, key.x, key.y, data), "Grava dois chunks naturais descartáveis")
        var bytes := FileAccess.get_file_as_bytes(ChunkStorage.chunk_path(folder, key.x, key.y))
        _check(bytes.size() > 12 and bytes.decode_u32(0) == ChunkStorage.MAGIC, "Chunk real em CBT1")
        saved[key] = bytes
    return saved


func _same_garden_chunks(game: OdranFixture, old: Dictionary) -> bool:
    var folder: String = game.save_manager.world_path(game.world_id)
    for key: Vector2i in old:
        if FileAccess.get_file_as_bytes(ChunkStorage.chunk_path(folder, key.x, key.y)) != old[key]:
            return false
        if ChunkStorage.read_chunk(folder, key.x, key.y) != game.world.chunks[key].blocks:
            return false
    return true


func _garden_and_ritual(game: OdranFixture, legacy: bool) -> void:
    var world := game.world
    var layer := game.root_grotto
    var ritual := game.odran_ritual
    var above := GARDEN_FEET + Vector3.UP * 64.0
    game.player.move(above, true)
    await process_frame
    if layer.theme != &"garden" or layer.plan.is_empty():
        _check(false, "O Jardim real ainda não está na semente/região de referência: " + str(layer.plan))
        return
    var bytes_before := _save_snapshots(game)
    var chunks_before := _snapshot_garden_chunks(game)
    var light_cells := _light_in_garden(layer.plan, GARDEN_FEET)
    var light_before := _lighting(world, light_cells)
    var terrain_before := _terrain_hashes(world)
    var signals := _profile_flags(game)
    var regional: Dictionary = LakePlan.plan(world.generator, Vector2i(6, -1))
    var outside := await _idle(game)
    _check(outside == Vector3i.ZERO and ritual.get_child_count() == 0
        and layer.local_name().is_empty() and layer.views.is_empty(), "Superfície sem ator, altar, mesh ou consulta")
    _check(regional.is_empty() == legacy and game.meta.has("silent_lakes_layout") != legacy,
        "A bacia da Maré existe apenas no gerador novo; o legado mantém o mesmo layout")
    var enter_times: Array[int] = []
    var entry := Vector3i.ZERO
    var geometry := {}
    for i in GARDEN_ROUNDS + 1:
        var before: Vector3i = world.counters()
        var t := Time.get_ticks_usec()
        game.player.move(GARDEN_FEET)
        var took := Time.get_ticks_usec() - t
        if i == 0:
            entry = world.counters() - before
            geometry = _snapshot(layer)
        else:
            enter_times.append(took)
            _check(entry == world.counters() - before and geometry == _snapshot(layer),
                "Reentrada recompõe mesmo hash e não replaneja região")
        if i < GARDEN_ROUNDS:
            var old: Node3D = ritual.pedestal
            game.player.move(above)
            await process_frame
            _check(not is_instance_valid(old) and ritual.get_child_count() == 0 and layer.views.is_empty(),
                "Saída retira altar e lotes imediatamente do controlador")
    if not is_instance_valid(ritual.pedestal) or geometry.is_empty():
        _check(false, "Jardim existe, mas sem altar ou lotes em " + str(GARDEN_FEET))
        return
    var altar: Node3D = ritual.pedestal
    _check(ritual.current_region == GARDEN and not ritual.armed and ritual.get_child_count() == 1
        and not is_instance_valid(game.mobs.encounter_actor) and not ritual.is_processing()
        and not ritual.is_physics_processing() and not layer.is_processing() and not layer.is_physics_processing(),
        "A exploração cria só uma apresentação de ritual, nenhum ator/processo por quadro")
    _check(layer.local_name() == "Jardim Petrificado" and entry.x == 0 and entry.y > 0 and entry.z <= 12,
        "Tema correto e sondas locais; reentrada sem consulta de colunas")
    var budget := _geometry_budget(layer, altar)
    var mesh_nodes := _mesh_bodies(altar)
    var material_resources := _resources(layer)
    var idle := await _idle(game)
    var body := GardenBody.new()
    body.pos = GARDEN_FEET
    body.move(world, GARDEN_STEP)
    var crossed := body.pos.distance_to(GARDEN_FEET + GARDEN_STEP) < 0.005
    body.move(world, Vector3.DOWN * 0.05)
    _check(crossed and body.on_floor, "Duas células adjacentes do cenário permitem caminhar e têm chão")
    var before_walk: Vector3i = world.counters()
    for i in 80:
        game.player.move(GARDEN_FEET + GARDEN_STEP * float(1 - (i & 1)))
    var moved: Vector3i = world.counters() - before_walk
    _check(idle == Vector3i.ZERO and moved == Vector3i.ZERO and material_resources == _resources(layer)
        and altar == ritual.pedestal and _mesh_bodies(altar) == mesh_nodes and signals == _profile_flags(game),
        "60 quadros parados e 80 mudanças completas de célula sem ler voxels, reconstruir ou adicionar listeners")
    var ray := _garden_ray(world, ritual)
    if ray.is_empty():
        _check(false, "A aproximação natural não dá uma mira válida do ritual")
        return
    var attempts := {"count": 0, "region": Vector2i.ZERO, "nested": false, "already_open_message": false}
    ritual.ritual_opened.connect(func(region: Vector2i) -> void:
        attempts.count += 1
        attempts.region = region
        if attempts.count == 1:
            attempts.nested = ritual.use_in_view(ray.eye, ray.direction, 4.0, ray.target)
            attempts.already_open_message = "já foi aberto" in game.messages.back())
    var click_times: Array[int] = []
    var click_delta := Vector3i.ZERO
    if legacy:
        var before: Vector3i = world.counters()
        var t := Time.get_ticks_usec()
        var consumed: bool = ritual.use_in_view(ray.eye, ray.direction, 4.0, ray.target)
        click_times.append(Time.get_ticks_usec() - t)
        click_delta = world.counters() - before
        var answer: String = game.messages.back() if not game.messages.is_empty() else ""
        _check(consumed and ritual.current_mask == LEGACY_MASK and not ritual.armed and attempts.count == 0
            and "Maré" in answer and "mundo novo" in answer and _save_snapshots(game) == bytes_before
            and game.save_attempts == 0 and not game.meta.has("silent_lakes_layout"),
            "Cinco registros pré-Lagos explicitam a falta da Maré sem converter nem regravar o mundo")
    else:
        # Ter os itens obtidos via Criativo/de outra fonte não substitui os seis comprovantes.
        var only_items := ALL_BITS
        var use_geometry := _snapshot(layer)
        for missing in ALL_SEALS.size():
            var mask := ALL_BITS ^ (1 << missing)
            _apply_seals(game, mask, true)
            _apply_seals(game, only_items, false)
            var items_before := game.inventory.serialize()
            var before: Vector3i = world.counters()
            var t := Time.get_ticks_usec()
            var consumed: bool = ritual.use_in_view(ray.eye, ray.direction, 4.0, ray.target)
            click_times.append(Time.get_ticks_usec() - t)
            if missing == 0:
                click_delta = world.counters() - before
            else:
                _check(click_delta == world.counters() - before, "Cada tentativa só revalida o apoio local")
            _check(consumed and ritual.current_mask == mask and not ritual.armed and game.save_attempts == 0
                and attempts.count == 0 and game.inventory.serialize() == items_before
                and _save_snapshots(game) == bytes_before and not game.meta.has("odran_ritual"),
                "Faltando bit %d, nem seis itens falsos gravam, consomem ou abrem o portal" % missing)
        _check(geometry == use_geometry and _snapshot(layer) == geometry and altar == ritual.pedestal
            and _mesh_bodies(altar) == mesh_nodes,
            "Atualizar os seis encaixes reaproveita os mesmos nós/overlay")
        _apply_seals(game, ALL_BITS, true)
        _apply_seals(game, 0, false)
        var bag := game.inventory.serialize()
        var blocked: bool = ritual.use_in_view(ray.eye, ray.direction, 4.0, {"dist": 0.04})
        _check(not blocked and game.save_attempts == 0 and attempts.count == 0,
            "Uma obstrução entre mira e altar impede ativação mesmo com seis registros")
        var consumed: bool = ritual.use_in_view(ray.eye, ray.direction, 4.0, ray.target)
        for i in 20:
            ritual.use_in_view(ray.eye, ray.direction, 4.0, ray.target)
        var reopened: Dictionary = game.save_manager.load_meta(game.world_id)
        _check(consumed and ritual.armed and ritual.current_mask == ALL_BITS and attempts.count == 1
            and attempts.nested and attempts.already_open_message and attempts.region == GARDEN
            and game.save_attempts == 1 and game.inventory.serialize() == bag
            and reopened.get("odran_ritual") == "%d,%d" % [GARDEN.x, GARDEN.y]
            and reopened.get("player", {}).get("inventory", []) == bag and not is_instance_valid(game.mobs.encounter_actor),
            "Seis registros abrem sem itens; uso reentrante e 20 cliques não consomem, duplicam ou gravam")
        _check(is_instance_valid(altar) and altar == ritual.pedestal
            and mesh_nodes == _mesh_bodies(altar) and _snapshot(layer) == geometry,
            "Abrir altera só a apresentação; o altar e a geometria do Jardim são os mesmos")
        game.player.move(above, true)
        await process_frame
        _check(not is_instance_valid(altar) and ritual.get_child_count() == 0 and layer.get_child_count() == 0,
            "Saída após abrir remove toda a apresentação")
        game.meta = reopened
        game.player.move(GARDEN_FEET, true)
        await process_frame
        var reopened_idle := await _idle(game)
        _check(ritual.armed and ritual.current_mask == ALL_BITS and ritual.get_child_count() == 1
            and reopened_idle == Vector3i.ZERO and game.save_attempts == 1 and _snapshot(layer) == geometry
            and not is_instance_valid(game.mobs.encounter_actor) and signals == _profile_flags(game),
            "Reentrada com manifesto lido conserva ritual aberto, sem ator, churn de sinais ou nova gravação")
    var same_light := light_before == _lighting(world, light_cells)
    var same_terrain := terrain_before == _terrain_hashes(world)
    _check(light_cells.size() == 42 and light_before[0][0] == 1 and light_before[1][0] == 7
        and same_light and same_terrain and _same_garden_chunks(game, chunks_before)
        and world.desired_writes == 0 and world.lighting_writes == 0 and _light_nodes_created == 0,
        "Os 42 pontos de luz/spawn no mesmo salão, terreno/cache e bytes CBT1 não mudam")
    _check(click_delta.x == 0 and click_delta.y > 0 and click_delta.z <= 8,
        "O clique só confirma a posição/aproximação locais do ritual")
    game.player.move(above, true)
    await process_frame
    _check(layer.get_child_count() == 0 and ritual.get_child_count() == 0
        and game.save_manager.chunk_format(game.meta) == 1 and int(game.meta.version) == 3,
        "Sem nós ao sair, sem migração do manifesto v3/CBT1")
    print("ODRAN_GATE_METRICS legacy=", legacy, " entry_samples=", enter_times.size(),
        " entry_p50_p95_us=", _percentiles(enter_times), " click_samples=", click_times.size(),
        " click_p50_p95_us=", _percentiles(click_times), " entry_columns_voxels_readiness=", entry,
        " click_columns_voxels_readiness=", click_delta, " idle=", idle, " cell_moves=", moved,
        " flags_open_events=", attempts.count, " saves=", game.save_attempts, " reopened_in_signal=", attempts.nested,
        " geometry_hash=", hash(geometry),
        " budget=", budget, " light_spawn_points=", light_cells.size(), " same_light=", same_light,
        " same_terrain=", same_terrain, " terrain_writes=", world.desired_writes)


func _garden_ray(world: Node, ritual: Node) -> Dictionary:
    var target: Vector3 = ritual.pedestal.global_position + Vector3.UP * 0.85
    var at: Vector3i = ritual._site.approach
    var eye := Vector3(at) + Vector3(0.5, 1.62, 0.5)
    var direction := eye.direction_to(target)
    return {"eye": eye, "direction": direction, "target": world.raycast(eye, direction, 4.0)}


func _geometry_budget(layer: Node3D, altar: Node3D) -> Dictionary:
    var triangles := 0
    var marks := 0
    var materials := {}
    for key: Vector2i in layer.views:
        var view: MeshInstance3D = layer.views[key]
        var mesh: ArrayMesh = view.mesh
        var n: int = layer.sites_by_chunk[key].size()
        _check(mesh.get_surface_count() == 1 and mesh.surface_get_array_index_len(0) > 0
            and view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
            "Um lote indexado por chunk, sem sombra")
        if mesh.get_surface_count() == 1:
            var material := mesh.surface_get_material(0) as StandardMaterial3D
            _check(material != null and not material.emission_enabled
                and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
                "Material opaco/fosco sem emissão de luz")
            if material != null:
                materials[material.get_instance_id()] = true
            var result := _tris(mesh)
            _check(result > 0 and result <= n * 162, "Teto de 162 triângulos por marca")
            triangles += result
        marks += n
    var total := 0
    var visible := 0
    var altar_count := 0
    for node: MeshInstance3D in altar.find_children("*", "MeshInstance3D", true, false):
        total += 1
        if node.visible:
            visible += 1
            if node.mesh is ArrayMesh and node.mesh.get_surface_count() == 1:
                altar_count += _tris(node.mesh)
        _check(node.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "Altar não projeta sombras")
    _check(materials.size() == 1 and layer.get_child_count() == layer.views.size()
        and marks > 0 and total == 10 and visible == 9 and altar_count > 0 and altar_count <= 1200,
        "Um material do Jardim, e 9/10 malhas visíveis do altar; orçamento ≤1200 triângulos")
    return {"marks": marks, "chunks": layer.views.size(), "triangles": triangles, "altar_meshes": total,
        "altar_visible": visible, "altar_visible_triangles": altar_count}


func _mesh_bodies(altar: Node3D) -> Array[int]:
    var ids: Array[int] = []
    for node: MeshInstance3D in altar.find_children("*", "MeshInstance3D", true, false):
        ids.append(node.get_instance_id())
    return ids
