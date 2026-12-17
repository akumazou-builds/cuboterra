extends "res://tools/check_root_grotto_scene.gd"
## Cena real em Sobrevivência/Pacífico, mundo descartável CBT1/v3.
## A única posição iniciada pela fixture é o spawn na galeria pré-salão.
## A entrada, saída e volta usam controles normais; a reabertura usa o menu.
const FURNACE_THEME := &"furnace"
const FURNACE_TITLE := "Fornalhas da Terra"
# A trilha é uma passagem natural existente, sem paredes ou piso editados.
const FURNACE_REGION := Vector2i(-1, 4)
const FURNACE_ROUTE: Array[Vector3i] = [
    Vector3i(-103,16,560), Vector3i(-102,15,560), Vector3i(-101,15,560),
    Vector3i(-100,15,560), Vector3i(-99,15,560), Vector3i(-98,14,560),
    Vector3i(-97,14,560), Vector3i(-96,14,560), Vector3i(-95,14,560),
    Vector3i(-94,14,560), Vector3i(-93,14,560), Vector3i(-92,14,560),
    Vector3i(-91,14,560), Vector3i(-90,14,560), Vector3i(-89,14,560),
]

var world_id := ""
var teleports := 0
var completed_scene := false


func saw_teleport(_at: Vector3) -> void:
    teleports += 1


func open_furnace_world() -> bool:
    if not root.get_node("Game").start_world(world_id):
        return false
    await scene_changed
    game = current_scene
    for i in 1800:
        if game.started:
            game.player.teleported.connect(saw_teleport)
            return true
        await physics_frame
    return false


func create_furnace_world() -> bool:
    var saves := root.get_node("SaveManager")
    world_id = saves.create_world("Fornalhas da Terra QA", SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var p := feet(FURNACE_ROUTE.front())
    meta["player"] = {"pos": [p.x, p.y, p.z], "flying": false}
    return saves.save_meta(world_id, meta) and await open_furnace_world()


func walk_furnace(reverse: bool) -> bool:
    var total := FURNACE_ROUTE.size()
    for n in range(1, total):
        var i := total - 1 - n if reverse else n
        var cell := FURNACE_ROUTE[i]
        if not await visit(feet(cell), 0.27, 190):
            print("FORNALHAS passo ", i, " reverso=", reverse, " alvo=", cell, " jogador=", game.player.global_position)
            return false
        if absf(game.player.global_position.y - float(cell.y)) > 1.24:
            print("FORNALHAS piso inesperado em ", cell, " jogador=", game.player.global_position)
            return false
    await ticks(14)
    var p: Vector3 = game.player.global_position
    var goal := feet(FURNACE_ROUTE.front() if reverse else FURNACE_ROUTE.back())
    return p.distance_to(goal) < 0.48 and game.player.body.on_floor and not game.player.flying         and not game.player.in_water and not game.stats.dead


func wait_furnaces(controller: Node3D, expected: Array[String], timeout := 350) -> bool:
    for i in timeout:
        var paths := stable_signature(controller)
        if (not paths.is_empty() if expected.is_empty() else paths == expected)                 and controller.region == FURNACE_REGION and controller.theme == FURNACE_THEME                 and controller.local_name() == FURNACE_TITLE:
            return true
        await physics_frame
    print("FORNALHAS sem confirmação de vista: ", controller.region, " ", controller.theme,
        " ", controller.plan, " jogador=", game.player.global_position)
    return false


func voxel(p: Vector3i) -> int:
    return game.world.get_block(p.x, p.y, p.z)


func lights_in_game() -> Array[int]:
    var ids: Array[int] = []
    for node: Node in game.find_children("*", "Light3D", true, false):
        if not node.is_queued_for_deletion():
            ids.append(node.get_instance_id())
    ids.sort()
    return ids


func no_special_encounter() -> bool:
    var brota = game.dona_brota_encounter
    var vitral = game.vitral_encounter
    var ferrum = game.ferrum_encounter
    var barao = game.barao_encounter
    var mine = game.mine_encounter
    return not is_instance_valid(game.mobs.encounter_actor) \
        and not is_instance_valid(brota.boss) and not is_instance_valid(brota.marker) \
        and not is_instance_valid(vitral.boss) and not is_instance_valid(vitral.pedestal) \
        and not is_instance_valid(ferrum.boss) and not is_instance_valid(ferrum.pedestal) \
        and not is_instance_valid(barao.boss) and not is_instance_valid(barao.pedestal) \
        and not is_instance_valid(mine.boss) \
        and game.drops.get_child_count() == 0


func fresh_instances(before: Array[int], after: Array[int]) -> bool:
    if before.is_empty() or before.size() != after.size():
        return false
    for id in before:
        if after.has(id):
            return false
    return true


func bases_for(controller: Node3D) -> Array[Vector3i]:
    var base_cells: Array[Vector3i] = []
    for key: Vector2i in controller.views:
        for site: Dictionary in controller.sites_by_chunk.get(key, []):
            base_cells.append(Vector3i(key.x << 4, 0, key.y << 4) + Vector3i(site.cell))
    base_cells.sort()
    return base_cells


func cell_lights(points: Array[Vector3i]) -> PackedByteArray:
    var result_data := PackedByteArray()
    for pos: Vector3i in points:
        result_data.append(game.world.local_light(pos))
        result_data.append(game.world.emitter_light(pos))
        result_data.append(int(game.world.allows_hostile_light(pos)))
    return result_data


func verify_furnace_geometry(controller: Node3D) -> void:
    var identities := {}
    var local := true
    var physical := true
    var supports_ok := true
    var vertices_ok := true
    var route_clear := true
    var vertices := 0
    var sites := 0
    var max_height := 0.0
    for key: Vector2i in controller.views:
        var view: MeshInstance3D = controller.views[key]
        var mesh := view.mesh as ArrayMesh if is_instance_valid(view) else null
        if mesh == null or mesh.get_surface_count() != 1:
            local = false
            continue
        var origin := Vector3i(key.x << 4, 0, key.y << 4)
        local = local and view.get_parent() == controller and view.visible and view.position.is_equal_approx(Vector3(origin))
        local = local and not identities.has(view.get_instance_id()) \
            and Vector2i(key.x >> 3, key.y >> 3) == FURNACE_REGION \
            and game.world.is_simulation_active(origin.x, origin.z)
        physical = physical and view.get_child_count() == 0 and not view.is_processing() and not view.is_physics_processing()
        identities[view.get_instance_id()] = true
        var bounds: Array[AABB] = []
        for site: Dictionary in controller.sites_by_chunk.get(key, []):
            var c: Vector3i = origin + site.cell
            var s: Vector3i = site.support_cell
            supports_ok = supports_ok and site.support == Vector3i.DOWN and s == c + Vector3i.DOWN \
                and game.world.is_solid(s.x,s.y,s.z) and voxel(c) == Ids.AIR \
                and voxel(c + Vector3i.UP) == Ids.AIR and voxel(c + Vector3i.UP * 2) == Ids.AIR
            bounds.append(AABB(Vector3(c), Vector3(1.0, 1.52, 1.0)).grow(0.002))
            sites += 1
        var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        vertices += points.size()
        for p: Vector3 in points:
            var at := view.to_global(p)
            var assigned := false
            for box: AABB in bounds:
                if box.has_point(at):
                    assigned = true
                    max_height = maxf(max_height, at.y - box.position.y - 0.002)
                    break
            vertices_ok = vertices_ok and assigned
            if route_clear:
                for traveler: Vector3 in route_positions:
                    if absf(at.x - traveler.x) < 0.31 and absf(at.z - traveler.z) < 0.31 \
                            and at.y >= traveler.y - 0.01 and at.y < traveler.y + 1.81:
                        route_clear = false
                        break
    for child: Node in controller.get_children():
        if not child.is_queued_for_deletion():
            local = local and identities.has(child.get_instance_id())
    result(local and sites > 0 and vertices > 0 and controller.views.size() == controller.sites_by_chunk.size(),
        "uma malha local por chunk ativo de Fornalhas, nenhum nó ou lote duplicado")
    result(supports_ok and vertices_ok, "os vértices ficam nas células previstas e cada peça tem apoio seco com três ares livres")
    result(physical and route_clear and not controller.is_processing() and not controller.is_physics_processing() \
        and controller.find_children("*", "CollisionObject3D", true, false).is_empty() \
        and controller.find_children("*", "Light3D", true, false).is_empty(),
        "decoração não toca o corpo no caminho, nem tem colisão, fonte de luz ou processo próprio")
    print("FORNALHAS lotes=", controller.views.size(), " sítios=", sites, " vértices=", vertices,
        " altura geométrica máxima=", snappedf(max_height, 0.001), " amostras caminhadas=", route_positions.size())


func visual_changes_nothing(controller: Node3D) -> void:
    # Síncrono de propósito: simulação ambiente não transcorre entre amostras.
    # Este teste só toca os caches de decoração, não move o corpo do jogador.
    var base := bases_for(controller)
    var sources := cell_lights(base)
    var snapshots := {}
    var signature := stable_signature(controller)
    var revision: int = game.world.terrain_revision
    for key: Vector2i in controller.views:
        var chunk = game.world.chunks[key]
        snapshots[key] = [chunk.blocks.duplicate(), chunk.modified, chunk.torches.duplicate()]
    var here: Vector3 = game.player.global_position
    controller._on_player_cell(here + Vector3.UP * 48.0)
    var hidden: bool = controller.views.is_empty()
    var light_hidden := cell_lights(base)
    controller._on_player_cell(here)
    var same: bool = game.world.terrain_revision == revision
    for key: Vector2i in snapshots:
        var chunk = game.world.chunks[key]
        var prior: Array = snapshots[key]
        same = same and chunk.blocks == prior[0] and chunk.modified == prior[1] and chunk.torches == prior[2]
    result(hidden and same and stable_signature(controller) == signature,
        "reconstruir só a apresentação preserva bytes de cada chunk, tochas, revisão e marca de alteração")
    result(sources == light_hidden and sources == cell_lights(base),
        "remover e remontar a malha não muda a luz real nem a regra de nascimento nos sítios")
    await process_frame


func check_furnace_route() -> void:
    if not result(FURNACE_ROUTE.size() > 4 and await create_furnace_world(), "abre cena descartável na galeria natural"):
        return
    settings.auto_jump = true
    await ticks(14)
    var controller = game.root_grotto
    var existing_lights := lights_in_game()
    var center: Vector3i = controller.plan.get("center", Vector3i.ZERO)
    if not result(controller.theme == FURNACE_THEME and controller.region == FURNACE_REGION \
            and center != Vector3i.ZERO and game.world.is_simulation_active(center.x, center.z) \
            and stable_signature(controller).is_empty() and controller.local_name().is_empty() and no_special_encounter(),
            "chunks do salão já simulando mas sem fornalhas, itens, focos ou chefes enquanto fora de alcance"):
        return
    if not result(await walk_furnace(false), "entra pelo túnel seco só com controles, sem teleporte nem voo"):
        return
    var blank: Array[String] = []
    if not result(await wait_furnaces(controller, blank), "Fornalhas da Terra ativa e dá nome ao salão certo"):
        return
    result(no_special_encounter() and lights_in_game() == existing_lights,
        "o tema novo não gera luz de cena, tocha, item caído, foco ou inimigo de encontro")
    verify_furnace_geometry(controller)
    var signature := stable_signature(controller)
    var payload := mesh_payloads(controller)
    var ids := chunk_view_ids(controller)
    var lights := cell_lights(bases_for(controller))
    if not result(await walk_furnace(true) and controller.views.is_empty() \
            and controller.sites_by_chunk.is_empty() and controller.local_name().is_empty()
            and controller.get_child_count() == 0,
            "sair a pé libera malhas, sítios e nome sem deixar nós locais vivos"):
        return
    if not result(await walk_furnace(false) and await wait_furnaces(controller, signature),
            "volta pelo mesmo corredor e as fornalhas recompõem os mesmos sítios"):
        return
    result(fresh_instances(ids, chunk_view_ids(controller)) and mesh_payloads(controller) == payload \
        and cell_lights(bases_for(controller)) == lights,
        "segunda entrada cria só lotes novos e recompõe vértices, normais, cores, índices e luz real iguais")
    await visual_changes_nothing(controller)
    var prior := chunk_view_ids(controller)
    var here: Vector3 = game.player.global_position
    game._leave_to_menu()
    await scene_changed
    if not result(await open_furnace_world(), "sai pelo menu e reabre o mesmo save CBT1/v3"):
        return
    controller = game.root_grotto
    if not result(await wait_furnaces(controller, signature), "volta na posição salva e remonta a decoração exatamente uma vez"):
        return
    result(fresh_instances(prior, chunk_view_ids(controller)) and mesh_payloads(controller) == payload \
        and game.player.global_position.distance_to(here) < 0.55,
        "reabertura recupera posição, sítios, vértices e índices, sem reutilizar ou duplicar nós antigos")
    result(int(game.meta.get("version", 0)) == 3 and game.world._chunk_format == 1 \
        and no_special_encounter() and cell_lights(bases_for(controller)) == lights and teleports == 0 \
        and not game.player.flying,
        "sem teleporte ou voo; save, luz ambiente de jogo, ausência de itens e inimigos especiais preservados")
    completed_scene = true


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    await check_furnace_route()
    result(completed_scene, "o playtest completou entrada, saída, volta e reabertura; nenhuma saída silenciosa")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Fornalhas da Terra na cena: ", failures, " falhas")
    quit(int(failures != 0))
