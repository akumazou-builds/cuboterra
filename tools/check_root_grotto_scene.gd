extends SceneTree
## Cena real descartável: começa na galeria natural, antes do alcance da
## decoração, e caminha até o salão. Só o teste de streaming usa teleporte.
## --mine-surface confere separadamente a entrada no patamar da mina.
const Ids = preload("res://scripts/core/ids.gd")
const Terrain = preload("res://scripts/voxel/terrain_generator.gd")
const SEED := 1557406479
const MINE_REGION := Vector2i(-2, 2)
# Último trecho do corredor natural de (-2,2) a (-2,3), semente de referência.
const APPROACH: Array[Vector3i] = [
    Vector3i(-208,21,426), Vector3i(-208,20,427), Vector3i(-208,19,428),
    Vector3i(-208,18,429), Vector3i(-208,17,430), Vector3i(-208,17,431),
    Vector3i(-208,17,432), Vector3i(-208,16,433), Vector3i(-208,16,434),
    Vector3i(-208,16,435), Vector3i(-208,15,436), Vector3i(-208,15,437),
    Vector3i(-208,15,438),
]

var failures := 0
var game: Node3D
var settings: Node
var route_positions: Array[Vector3] = []


func _initialize() -> void:
    run.call_deferred()


func result(ok: bool, name: String) -> bool:
    print("PASS " if ok else "FAIL ", name)
    failures += int(not ok)
    return ok


func ticks(n: int) -> void:
    for i in n:
        await physics_frame


func feet(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.02, 0.5)


func chunk_of(cell: Vector3i) -> Vector2i:
    return Vector2i(cell.x >> 4, cell.z >> 4)


func start_world(spawn: Vector3) -> bool:
    var saves = root.get_node("SaveManager")
    var id: String = saves.create_world("Gruta QA", SEED, Ids.MODE_CREATIVE, 2, 4)
    if id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(id)
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false}
    if not saves.save_meta(id, meta):
        return false
    if not root.get_node("Game").start_world(id):
        return false
    await scene_changed
    game = current_scene
    for i in 1800:
        if game.started:
            return true
        await physics_frame
    return false


func visit(p: Vector3, tolerance := 0.40, max_frames := 240) -> bool:
    var player = game.player
    Input.action_press("move_forward")
    for i in max_frames:
        var at: Vector3 = player.global_position
        route_positions.append(at)
        var aim := Vector2(p.x - at.x, p.z - at.z)
        if aim.length() < tolerance:
            Input.action_release("move_forward")
            await ticks(2)
            route_positions.append(player.global_position)
            return true
        player.rotation.y = atan2(-aim.x, -aim.y)
        player.head.rotation.x = 0.0
        await physics_frame
    Input.action_release("move_forward")
    print("ROTA travada em ", player.global_position, " alvo=", p)
    return false


func descend(access: Dictionary) -> bool:
    var positions: Array[Vector3i] = access.path
    var use_auto_jump: bool = settings.auto_jump
    settings.auto_jump = false
    var ok := true
    for i in range(positions.size() - 1, -1, -1):
        if not await visit(feet(positions[i]), 0.31):
            ok = false
            break
    ok = ok and await visit(feet(access.entry))
    await ticks(18)
    settings.auto_jump = use_auto_jump
    return ok and absf(game.player.global_position.y - float(access.entry.y)) <= 0.2 \
        and game.player.body.on_floor and not game.player.flying and not game.stats.dead


func finish() -> void:
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Gruta na cena: ", failures, " falhas")
    quit(int(failures != 0))


func walk_grotto() -> bool:
    for i in range(2, APPROACH.size()):
        if not await visit(feet(APPROACH[i]), 0.28):
            return false
    await ticks(18)
    var at: Vector3 = game.player.global_position
    var want := feet(APPROACH.back())
    return Vector2(at.x - want.x, at.z - want.z).length() <= 0.45 and absf(at.y - want.y) <= 0.18 \
        and game.player.body.on_floor and not game.player.flying and not game.stats.dead


func stable_signature(controller) -> Array[String]:
    var values: Array[String] = []
    for chunk: Vector2i in controller.views:
        var mesh: MeshInstance3D = controller.views[chunk]
        if not is_instance_valid(mesh) or not mesh.visible:
            continue
        for site: Dictionary in controller.sites_by_chunk.get(chunk, []):
            values.append("%s/%s:%s=%s" % [chunk, site.cell, site.support_cell, site.variant])
    values.sort()
    return values


func check_geometry(controller) -> void:
    var all_local := true
    var all_clear := true
    var all_drawable := true
    var total_vertices := 0
    for chunk: Vector2i in controller.views:
        var visual: MeshInstance3D = controller.views[chunk]
        var array := visual.mesh as ArrayMesh
        if array == null or array.get_surface_count() != 1:
            all_drawable = false
            continue
        all_drawable = all_drawable and visual.get_child_count() == 0 and visual.is_inside_tree()
        var origin := Vector3i(chunk.x * 16, 0, chunk.y * 16)
        var sites: Array = controller.sites_by_chunk.get(chunk, [])
        var bounds: Array[AABB] = []
        for site: Dictionary in sites:
            var local: Vector3i = site.cell
            bounds.append(AABB(Vector3(origin + local), Vector3.ONE).grow(0.002))
        var points: PackedVector3Array = array.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        total_vertices += points.size()
        for point: Vector3 in points:
            var at: Vector3 = visual.to_global(point)
            var in_site := false
            for box: AABB in bounds:
                if box.has_point(at):
                    in_site = true
                    break
            all_local = all_local and in_site
            if not all_clear:
                continue
            for p: Vector3 in route_positions:
                if absf(p.x - at.x) < 0.30 and absf(p.z - at.z) < 0.30 and at.y >= p.y and at.y < p.y + 1.8:
                    all_clear = false
                    break
    result(all_drawable and total_vertices > 0, "cada chunk desenha só uma malha sem corpos de colisão")
    result(all_local, "vértices ficam nas células decorativas atribuídas")
    result(all_clear, "geometria das raízes não invade o volume percorrido pelo jogador")
    print("GRUTA cena batches=", controller.views.size(), " vertices=", total_vertices, " amostras_rota=", route_positions.size())


func test_visual_does_not_edit_world(controller) -> void:
    # Natural water and falling blocks can dirty a chunk while the player
    # walks. Compare a synchronous presentation-only transition so no
    # environmental tick can be incorrectly attributed to the decorations.
    var snapshots := {}
    var revised: int = game.world.terrain_revision
    for key: Vector2i in controller.views:
        var chunk = game.world.chunks[key]
        snapshots[key] = [chunk.blocks.duplicate(), chunk.modified]
    var start := stable_signature(controller)
    var here: Vector3 = game.player.global_position
    controller._on_player_cell(here + Vector3.UP * 48.0)
    var hidden: bool = controller.views.is_empty()
    controller._on_player_cell(here)
    var same: bool = revised == game.world.terrain_revision
    for key: Vector2i in snapshots:
        var chunk = game.world.chunks[key]
        var saved: Array = snapshots[key]
        same = same and chunk.blocks == saved[0] and chunk.modified == saved[1]
    result(hidden and same and stable_signature(controller) == start,
        "reconstruir apenas a apresentação não altera bytes, estado de save nem revisão do terreno")
    await process_frame


func contains_support(controller, support: Vector3i) -> bool:
    for key: Vector2i in controller.views:
        for site: Dictionary in controller.sites_by_chunk.get(key, []):
            if site.support_cell == support:
                return true
    return false


func chunk_view_ids(controller) -> Array[int]:
    var ids: Array[int] = []
    for visual: MeshInstance3D in controller.views.values():
        ids.append(visual.get_instance_id())
    ids.sort()
    return ids


func mesh_payloads(controller) -> Dictionary:
    var snapshots := {}
    for key: Vector2i in controller.views:
        var visual: MeshInstance3D = controller.views[key]
        if is_instance_valid(visual) and visual.mesh.get_surface_count() == 1:
            var data: Array = visual.mesh.surface_get_arrays(0)
            snapshots[key] = [data[Mesh.ARRAY_VERTEX], data[Mesh.ARRAY_NORMAL], data[Mesh.ARRAY_COLOR], data[Mesh.ARRAY_INDEX]]
    return snapshots


func wait_signature(controller, references: Array[String], deadline := 320) -> bool:
    for i in deadline:
        if stable_signature(controller) == references:
            return true
        await physics_frame
    return false


func unload_views(controller) -> bool:
    var keys: Array = controller.views.keys()
    game.player.frozen = true
    game.player.teleport(Vector3(1024.5, 124.0, 1024.5))
    for i in 480:
        var evicted: bool = controller.views.is_empty()
        for key: Vector2i in keys:
            evicted = evicted and not game.world.chunks.has(key) and not controller.sites_by_chunk.has(key)
        if evicted:
            return true
        await physics_frame
    return false


func all_supports_solid(controller) -> bool:
    for key: Vector2i in controller.views:
        for site: Dictionary in controller.sites_by_chunk.get(key, []):
            var s: Vector3i = site.support_cell
            if game.world.get_block(s.x, s.y, s.z) != Ids.STONE:
                return false
    return not controller.views.is_empty()


func test_support_and_stream(controller, references: Array[String]) -> void:
    var support := Vector3i.ZERO
    for chunk: Vector2i in controller.views:
        var sites: Array = controller.sites_by_chunk.get(chunk, [])
        if not sites.is_empty():
            support = sites[0].support_cell
            break
    if not result(support != Vector3i.ZERO and contains_support(controller, support), "há raiz com apoio identificado"):
        return
    var old: int = game.world.get_block(support.x, support.y, support.z)
    var position: Vector3 = game.player.global_position
    var before_ids := chunk_view_ids(controller)
    var before_mesh := mesh_payloads(controller)
    result(old == Ids.STONE and game.world.set_block(support.x, support.y, support.z, Ids.AIR),
        "remoção real do bloco de apoio no mundo descartável")
    for i in 90:
        if not contains_support(controller, support):
            break
        await physics_frame
    result(not contains_support(controller, support), "editar teto remove raiz, sem decoração flutuante")
    result(await unload_views(controller), "afastamento descarrega nós, sítios e chunks pelo streaming normal")
    game.player.teleport(position)
    var support_chunk := chunk_of(support)
    for i in 320:
        if game.world.is_simulation_active(support.x, support.z) and not controller.views.is_empty():
            break
        await physics_frame
    result(game.world.chunks.has(support_chunk) and game.world.get_block(support.x, support.y, support.z) == Ids.AIR,
        "o teto editado continua ausente após descarregar e voltar")
    result(not contains_support(controller, support) and all_supports_solid(controller),
        "fonte removida não reaparece flutuando nem após carregar seu chunk")
    result(game.world.set_block(support.x, support.y, support.z, old), "reposto o mesmo bloco do teto")
    result(await unload_views(controller), "segunda saída libera os lotes da Gruta")
    game.player.teleport(position)
    result(await wait_signature(controller, references), "retorno com apoio restaurado recria os mesmos sítios sem duplicar")
    var after := chunk_view_ids(controller)
    var no_reuse := true
    for id: int in before_ids:
        no_reuse = no_reuse and not after.has(id)
    result(no_reuse and after.size() == before_ids.size(), "nós destruídos foram recriados uma vez por chunk")
    result(not before_mesh.is_empty() and mesh_payloads(controller) == before_mesh,
        "vértices, normais, cores e índices são idênticos depois do retorno")
    game.player.frozen = false


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    if "--mine-surface" in OS.get_cmdline_user_args():
        var gen = Terrain.new(SEED, 1.0, false, 2)
        var access: Dictionary = gen.surface_access(MINE_REGION)
        if result(access.has("outside"), "patamar gerado para saída da mina") \
                and result(await start_world(feet(access.outside)), "abertura da cena real no patamar externo"):
            result(await descend(access), "trajeto da superfície à mina pelos controles, sem voo ou salto automático")
        await finish()
        return
    if not result(await start_world(feet(APPROACH[0])), "cena real iniciou na galeria existente antes da Gruta"):
        await finish()
        return
    var controller = game.get("root_grotto")
    if not result(is_instance_valid(controller), "integração das Grutas na cena"):
        await finish()
        return
    result(await visit(feet(APPROACH[1]), 0.28), "primeiro passo pela galeria ainda fora do salão")
    await ticks(10)
    var center: Vector3i = controller.plan.get("center", Vector3i.ZERO)
    result(center != Vector3i.ZERO and game.world.is_simulation_active(center.x, center.z),
        "salão já possui terreno ativo antes da decoração entrar em alcance")
    result(controller.views.is_empty() and controller.local_name() == "", "galeria fora do alcance não cria raízes nem anuncia Gruta")
    result(await walk_grotto(), "entrada no salão subterrâneo pela galeria, só pelo controle do jogador")
    var variants: Array[String] = []
    for i in 150:
        variants = stable_signature(controller)
        if not variants.is_empty():
            await ticks(10)
            variants = stable_signature(controller)
            break
        await physics_frame
    if not result(not variants.is_empty() and controller.local_name() != "", "raízes e nome entram em cena apenas perto da Gruta"):
        await finish()
        return
    result(controller.views.size() <= 16 and not controller.is_processing(), "decoração limitada e sem _process próprio")
    check_geometry(controller)
    await test_visual_does_not_edit_world(controller)
    await test_support_and_stream(controller, variants)
    await finish()
