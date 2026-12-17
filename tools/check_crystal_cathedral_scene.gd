extends "res://tools/check_root_grotto_scene.gd"
## Teste de cena real 4.7.2: caminhada antes/dentro/depois da catedral.
## Só o teste explícito de streaming usa teleporte para forçar descarte.
const CRYSTAL_SEED := 1557406479
const CRYSTAL_REGION := Vector2i(-4, 3)
const CRYSTAL_ROUTE: Array[Vector3i] = [
    Vector3i(-411,12,424), Vector3i(-412,11,424), Vector3i(-413,11,424),
    Vector3i(-414,11,424), Vector3i(-415,11,424), Vector3i(-416,11,424),
    Vector3i(-417,10,424), Vector3i(-418,10,424), Vector3i(-419,10,424),
    Vector3i(-420,10,424), Vector3i(-420,10,423), Vector3i(-420,10,422),
    Vector3i(-420,10,421),
]
const MAX_DROP := 1.0

var entrance_lights: Array[int] = []
var route_teleports := 0


func on_crystal_teleport(_p: Vector3) -> void:
    route_teleports += 1


func start_crystal() -> bool:
    var saves = root.get_node("SaveManager")
    var id: String = saves.create_world("Catedral de Cristal QA", CRYSTAL_SEED, Ids.MODE_SURVIVAL, 0, 4)
    if id.is_empty():
        return false
    var spawn := feet(CRYSTAL_ROUTE.front())
    var meta: Dictionary = saves.load_meta(id)
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false}
    if not saves.save_meta(id, meta) or not root.get_node("Game").start_world(id):
        return false
    await scene_changed
    game = current_scene
    for i in 1800:
        if game.started:
            return true
        await physics_frame
    return false


func block_at_crystal(p: Vector3i) -> int:
    return game.world.get_block(p.x, p.y, p.z)


func walk_stage(reverse: bool) -> bool:
    var total := CRYSTAL_ROUTE.size()
    for n in range(1, total):
        var i := total - 1 - n if reverse else n
        var cell := CRYSTAL_ROUTE[i]
        if not await visit(feet(cell), 0.26, 180):
            print("CRISTAL trecho reverso=", reverse, " i=", i, " alvo=", cell, " pos=", game.player.global_position)
            return false
        if absf(game.player.global_position.y - float(cell.y)) > 1.20:
            print("CRISTAL diferença de piso i=", i, " alvo=", cell, " pos=", game.player.global_position)
            return false
    await ticks(18)
    var player = game.player
    return player.global_position.distance_to(feet(CRYSTAL_ROUTE.front() if reverse else CRYSTAL_ROUTE.back())) < 0.46 \
        and player.body.on_floor and not player.flying and not player.in_water and not game.stats.dead


func lights_in_scene() -> Array[int]:
    var lights: Array[int] = []
    for node: Node in game.find_children("*", "Light3D", true, false):
        if not node.is_queued_for_deletion():
            lights.append(node.get_instance_id())
    lights.sort()
    return lights


func no_encounter(controller) -> bool:
    var brota = game.dona_brota_encounter
    var mine = game.mine_encounter
    return brota.arena.is_empty() and not is_instance_valid(brota.boss) and not is_instance_valid(brota.marker) \
        and not is_instance_valid(brota.warning) and not is_instance_valid(brota.eruption) \
        and not mine.layouts.has(controller.region) and not is_instance_valid(mine.boss) \
        and not is_instance_valid(game.mobs.encounter_actor)


func wait_crystal(controller, expected: Array[String], deadline := 320) -> bool:
    for i in deadline:
        var actual := stable_signature(controller)
        if (not actual.is_empty() if expected.is_empty() else actual == expected) \
                and controller.theme == &"crystal" and controller.region == CRYSTAL_REGION \
                and controller.local_name() == "Catedrais de Cristal":
            return true
        await physics_frame
    return false


func check_cathedral_geometry(controller) -> void:
    var verified_instances := {}
    var local := true
    var physical := true
    var supports_ok := true
    var vertices_ok := true
    var route_clear := true
    var vertices := 0
    var low_drop := 0.0
    var site_count := 0
    var walked_below := false
    for key: Vector2i in controller.views:
        var view: MeshInstance3D = controller.views[key]
        var mesh := view.mesh as ArrayMesh if is_instance_valid(view) else null
        if mesh == null or mesh.get_surface_count() != 1:
            local = false
            continue
        var origin := Vector3i(key.x << 4, 0, key.y << 4)
        local = local and view.get_parent() == controller and view.visible and view.position.is_equal_approx(Vector3(origin))
        local = local and not verified_instances.has(view.get_instance_id())
        local = local and Vector2i(key.x >> 3, key.y >> 3) == CRYSTAL_REGION \
            and game.world.is_simulation_active(origin.x, origin.z)
        physical = physical and view.get_child_count() == 0 and not view.is_processing() and not view.is_physics_processing()
        verified_instances[view.get_instance_id()] = true
        var bounding: Array[AABB] = []
        for site: Dictionary in controller.sites_by_chunk.get(key, []):
            var cell: Vector3i = origin + site.cell
            var support: Vector3i = site.support_cell
            supports_ok = supports_ok and site.support == Vector3i.UP and support == cell + Vector3i.UP \
                and block_at_crystal(cell) == Ids.AIR and game.world.is_solid(support.x, support.y, support.z)
            bounding.append(AABB(Vector3(cell), Vector3.ONE).grow(0.002))
            for traveler: Vector3 in route_positions:
                if Vector3i(traveler.floor()).x == cell.x and Vector3i(traveler.floor()).z == cell.z:
                    walked_below = walked_below or cell.y >= traveler.y + 2.0
            site_count += 1
        var points: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        vertices += points.size()
        for point: Vector3 in points:
            var at := view.to_global(point)
            var assigned := false
            for box: AABB in bounding:
                if not box.has_point(at):
                    continue
                assigned = true
                low_drop = maxf(low_drop, box.end.y - 0.002 - at.y)
                break
            vertices_ok = vertices_ok and assigned
            if route_clear:
                for traveler: Vector3 in route_positions:
                    if absf(at.x - traveler.x) < 0.30 and absf(at.z - traveler.z) < 0.30 \
                            and at.y >= traveler.y and at.y < traveler.y + 1.8:
                        route_clear = false
                        break
    for child: Node in controller.get_children():
        if not child.is_queued_for_deletion():
            local = local and verified_instances.has(child.get_instance_id())
    result(local and site_count > 0 and vertices > 0 and controller.views.size() == controller.sites_by_chunk.size(),
        "só uma malha local por chunk ativo de Cristal, sem duplicatas ou nós não cadastrados")
    result(supports_ok and vertices_ok and low_drop <= MAX_DROP,
        "cristais permanecem sob o apoio de teto e no próprio voxel decorado")
    result(walked_below and physical and route_clear and not controller.is_processing() \
        and controller.find_children("*", "CollisionObject3D", true, false).is_empty() \
        and controller.find_children("*", "Light3D", true, false).is_empty(),
        "sem colisão, luz ou processo próprio; malha não invade a cápsula da rota")
    print("CRISTAL lotes=", controller.views.size(), " sítios=", site_count, " vértices=", vertices,
        " altura máxima abaixo do teto=", snappedf(low_drop, 0.001), " amostras=", route_positions.size())


func finish_crystal() -> void:
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Catedral na cena: ", failures, " falhas")
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    if not result(await start_crystal(), "cena descartável iniciou na passagem seca anterior à Catedral"):
        await finish_crystal()
        return
    settings.auto_jump = true
    game.player.teleported.connect(on_crystal_teleport)
    var controller = game.root_grotto
    await ticks(12)
    entrance_lights = lights_in_scene()
    var center: Vector3i = controller.plan.get("center", Vector3i.ZERO)
    if not result(center != Vector3i.ZERO and game.world.is_simulation_active(center.x, center.z)
            and controller.views.is_empty() and controller.local_name().is_empty() and no_encounter(controller),
            "tetos/chunks já existem mas zero lotes e zero encontro no corredor anterior"):
        await finish_crystal()
        return
    if not result(await walk_stage(false), "chega ao salão natural pelos controles, em terra firme e sem voo"):
        await finish_crystal()
        return
    var empty: Array[String] = []
    if not result(await wait_crystal(controller, empty), "Catedrais de Cristal ativadas apenas no salão em alcance"):
        await finish_crystal()
        return
    result(no_encounter(controller) and lights_in_scene() == entrance_lights,
        "Catedral não cria luz/tocha de cena, Mina, arena, foco ou Dona Brota")
    check_cathedral_geometry(controller)
    var reference := stable_signature(controller)
    var payload := mesh_payloads(controller)
    var here: Vector3 = game.player.global_position
    var ids := chunk_view_ids(controller)
    result(await walk_stage(true) and controller.views.is_empty() and controller.local_name().is_empty()
        and controller.sites_by_chunk.is_empty(),
        "sair de volta a pé pelo corredor remove os lotes, sítios e nome local")
    result(route_teleports == 0, "entrada e saída observadas sem teleporte")
    result(await walk_stage(false) and await wait_crystal(controller, reference),
        "volta a pé recria os mesmos sítios uma única vez")
    result(await unload_views(controller), "afastamento para teste de streaming descarrega lotes e chunks originais")
    game.player.teleport(here)
    result(await wait_crystal(controller, reference), "streaming reúne os mesmos sítios após descarte dos chunks")
    var after_ids := chunk_view_ids(controller)
    var fresh := true
    for id: int in ids:
        fresh = fresh and not after_ids.has(id)
    result(fresh and after_ids.size() == ids.size() and not payload.is_empty() and mesh_payloads(controller) == payload,
        "reentrada sem duplicatas e com vértices, normais, cores e índices idênticos")
    game.player.frozen = false
    await test_visual_does_not_edit_world(controller)
    await finish_crystal()
