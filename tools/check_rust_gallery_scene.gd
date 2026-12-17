extends "res://tools/check_root_grotto_scene.gd"
## Entrada pelos controles em uma galeria gerada, no mundo descartável.
## Os únicos teleportes são os necessários para o teste de descarte dos chunks.
const RUST_SEED := 1557406479
const RUST_REGION := Vector2i(-2, 4)
const RUST_ROUTE: Array[Vector3i] = [
    Vector3i(-195,12,549), Vector3i(-195,12,550), Vector3i(-195,12,551),
    Vector3i(-195,12,552), Vector3i(-195,12,553), Vector3i(-195,12,554),
    Vector3i(-195,12,555), Vector3i(-195,12,556), Vector3i(-195,12,557),
    Vector3i(-195,11,558), Vector3i(-195,11,559), Vector3i(-195,11,560),
    Vector3i(-195,11,561), Vector3i(-195,11,562), Vector3i(-195,11,563),
    Vector3i(-195,11,564), Vector3i(-195,11,565), Vector3i(-195,10,566),
    Vector3i(-195,10,567), Vector3i(-195,10,568),
]

# Da boca do salão segue pelo piso até os dois degraus naturais da parede sul.
const WALL_ROUTE: Array[Vector3i] = [
    Vector3i(-195,10,568), Vector3i(-194,10,568), Vector3i(-193,10,568),
    Vector3i(-193,9,569), Vector3i(-193,9,570), Vector3i(-193,9,571),
    Vector3i(-193,9,572), Vector3i(-193,9,573), Vector3i(-193,9,574),
    Vector3i(-193,9,575), Vector3i(-193,9,576), Vector3i(-193,9,577),
    Vector3i(-193,9,578), Vector3i(-193,9,579), Vector3i(-193,10,580),
    Vector3i(-193,10,581), Vector3i(-193,11,582),
]

var rust_world_id := ""


func block_at(cell: Vector3i) -> int:
    return game.world.get_block(cell.x, cell.y, cell.z)


func rust_signature(controller) -> Array[String]:
    var values: Array[String] = []
    for chunk: Vector2i in controller.views:
        var view: MeshInstance3D = controller.views[chunk]
        if not is_instance_valid(view) or not view.visible or view.is_queued_for_deletion():
            continue
        for site: Dictionary in controller.sites_by_chunk.get(chunk, []):
            values.append("%s/%s:%s:%s=%s" % [chunk, site.cell, site.support_cell, site.support, site.variant])
    values.sort()
    return values


func wait_for_rust(controller, reference: Array[String], timeout := 360) -> bool:
    for i in timeout:
        var current := rust_signature(controller)
        if (not current.is_empty() if reference.is_empty() else current == reference) \
                and controller.theme == &"rust" and controller.local_name() == "Galerias Ferruginosas":
            return true
        await physics_frame
    return false


func make_rust_world() -> bool:
    var saves = root.get_node("SaveManager")
    rust_world_id = saves.create_world("Ferrugem QA", RUST_SEED, Ids.MODE_CREATIVE, 2, 4)
    if rust_world_id.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(rust_world_id)
    var spawn := feet(RUST_ROUTE.front())
    meta["player"] = {"pos": [spawn.x, spawn.y, spawn.z], "flying": false}
    if not saves.save_meta(rust_world_id, meta) or not root.get_node("Game").start_world(rust_world_id):
        return false
    await scene_changed
    game = current_scene
    for i in 1800:
        if game.started:
            return true
        await physics_frame
    return false


func walk_passage(route: Array[Vector3i], first := 1) -> bool:
    for i in range(first, route.size()):
        if not await visit(feet(route[i]), 0.26):
            return false
    await ticks(15)
    var at: Vector3 = game.player.global_position
    var want := feet(route.back())
    print("FERRUGEM chegada=", at, " alvo=", want)
    return Vector2(at.x - want.x, at.z - want.z).length() <= 0.43 and absf(at.y - want.y) <= 0.21 \
        and game.player.body.on_floor and not game.player.flying and not game.stats.dead


func by_chunk_unique(controller) -> bool:
    var seen := {}
    var count := 0
    for node: Node in controller.get_children():
        var view := node as MeshInstance3D
        if not is_instance_valid(view) or view.is_queued_for_deletion():
            continue
        count += 1
        var key := chunk_of(Vector3i(view.position))
        if seen.has(key) or controller.views.get(key) != view or not view.visible \
                or not game.world.is_simulation_active(key.x << 4, key.y << 4):
            return false
        seen[key] = true
    return count > 0 and count == controller.views.size() and count == controller.sites_by_chunk.size()


func supported_walls(controller) -> bool:
    var count := 0
    for chunk: Vector2i in controller.views:
        var base := Vector3i(chunk.x << 4, 0, chunk.y << 4)
        for site: Dictionary in controller.sites_by_chunk.get(chunk, []):
            var toward: Vector3i = site.support
            var cell: Vector3i = base + site.cell
            var support: Vector3i = site.support_cell
            if toward.y != 0 or abs(toward.x) + abs(toward.z) != 1 or cell + toward != support \
                    or block_at(cell) != Ids.AIR or block_at(support) not in [Ids.STONE, Ids.IRON_ORE]:
                return false
            count += 1
    return count > 0


func exclude_brota() -> bool:
    var encounter = game.get("dona_brota_encounter")
    return is_instance_valid(encounter) and encounter.arena.is_empty() \
        and not is_instance_valid(encounter.boss) and not is_instance_valid(encounter.marker)


func choose_pickable_wall(controller) -> Dictionary:
    var eye: Vector3 = game.player.eye_position()
    for chunk: Vector2i in controller.views:
        var base := Vector3i(chunk.x << 4, 0, chunk.y << 4)
        for site: Dictionary in controller.sites_by_chunk.get(chunk, []):
            var support: Vector3i = site.support_cell
            var toward: Vector3i = site.support
            # Aim at the actual wall face behind the flakes, from a natural
            # walkable lane. A foreground block is never removed for the test.
            var on_face := Vector3(support) + Vector3.ONE * 0.5 - 0.48 * Vector3(toward)
            if eye.distance_to(on_face) > game.interaction.REACH:
                continue
            var hit: Dictionary = game.world.raycast(eye, eye.direction_to(on_face), game.interaction.REACH)
            if hit.get("pos") == support:
                return {"support": support, "point": on_face, "mesh_cell": base + site.cell}
    return {}


func mine_by_input(wall: Dictionary) -> bool:
    var player = game.player
    var support: Vector3i = wall.support
    var aim: Vector3 = wall.point - player.eye_position()
    player.rotation.y = atan2(-aim.x, -aim.z)
    player.head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
    await ticks(2)
    if game.interaction.target.get("pos") != support:
        print("FERRUGEM mira=", game.interaction.target, " apoio=", support)
        return false
    # Just the one swing. Poll until the chosen stone is gone so we don't
    # accidentally break the block behind it at the creative repeat interval.
    Input.action_press("attack")
    for i in 10:
        await physics_frame
        if block_at(support) == Ids.AIR:
            break
    Input.action_release("attack")
    await ticks(2)
    return block_at(support) == Ids.AIR


func examine_mining_and_unload(controller) -> void:
    var wall := choose_pickable_wall(controller)
    if not result(not wall.is_empty(), "apoio de parede minerável pela mira real da passagem sem remover bloco à frente"):
        return
    var support: Vector3i = wall.support
    var original := block_at(support)
    var here: Vector3 = game.player.global_position
    var references := rust_signature(controller)
    var before_mesh := mesh_payloads(controller)
    var before_ids := chunk_view_ids(controller)
    var own_chunk := chunk_of(wall.mesh_cell)
    var revision: int = game.world.terrain_revision
    result(await mine_by_input(wall) and game.world.terrain_revision > revision,
        "mineração no jogo removeu um bloco real de apoio da parede")
    for i in 90:
        if not contains_support(controller, support):
            break
        await physics_frame
    result(not contains_support(controller, support)
        and mesh_payloads(controller).get(own_chunk, []) != before_mesh.get(own_chunk, []),
        "o apoio minerado perde os estilhaços e a malha do próprio chunk é atualizada")
    var ore_changed: bool = not rust_signature(controller).is_empty()
    result(not ore_changed or supported_walls(controller), "todos os demais estilhaços visíveis continuam presos à parede")
    result(await unload_views(controller) and controller.local_name().is_empty(),
        "fora da região o streaming descarrega decoração, sítios e chunks")
    game.player.teleport(here)
    var support_chunk := chunk_of(support)
    for i in 360:
        if game.world.is_simulation_active(support.x, support.z) and controller.theme == &"rust":
            await ticks(6)
            break
        await physics_frame
    result(game.world.chunks.has(support_chunk) and block_at(support) == Ids.AIR and not contains_support(controller, support),
        "a parede editada persiste após descarregar e voltar, sem estilhaços flutuantes")
    result(game.world.set_block(support.x, support.y, support.z, original), "reposto precisamente o apoio original")
    result(await unload_views(controller), "segunda saída libera os lotes da galeria")
    game.player.teleport(here)
    result(await wait_for_rust(controller, references), "reentrada com a parede restaurada recompõe os mesmos sítios")
    var after_ids := chunk_view_ids(controller)
    var fresh := true
    for id: int in before_ids:
        fresh = fresh and not after_ids.has(id)
    result(fresh and after_ids.size() == before_ids.size() and by_chunk_unique(controller),
        "nós antigos descartados, uma única malha nova em cada chunk decorado ativo")
    result(not before_mesh.is_empty() and mesh_payloads(controller) == before_mesh,
        "vértices, normais, cores e índices idênticos na reentrada")
    game.player.frozen = false
    print("FERRUGEM suporte=", support, " pos=", here, " lotes=", before_ids.size())


func check_brota_theme() -> void:
    var settings_auto_jump: bool = settings.auto_jump
    settings.auto_jump = true
    game._leave_to_menu()
    await scene_changed
    if not result(await start_world(feet(APPROACH.front())), "reabertura da cena original das Grutas da Dona Brota"):
        return
    if not result(await walk_passage(APPROACH), "entrada física pela galeria conhecida das Raízes"):
        return
    var controller = game.get("root_grotto")
    var encounter = game.get("dona_brota_encounter")
    for i in 240:
        if not encounter.arena.is_empty() and not controller.views.is_empty():
            break
        await physics_frame
    result(controller.theme == &"roots" and controller.local_name() == "Grutas das Raízes"
        and not controller.views.is_empty()
        and not encounter.arena.is_empty() and is_instance_valid(encounter.marker)
        and not is_instance_valid(encounter.boss),
        "Grutas, raízes e foco da Dona Brota intactos; sem invocação automática ou sobreposição de temas")
    settings.auto_jump = settings_auto_jump


func finish_rust() -> void:
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Ferrugem na cena: ", failures, " falhas")
    quit(int(failures != 0))


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    if not result(await make_rust_world(), "cena real iniciou em um trecho natural seco antes da galeria ferruginosa"):
        await finish_rust()
        return
    var controller = game.get("root_grotto")
    if not result(is_instance_valid(controller), "controlador local carregado na cena"):
        await finish_rust()
        return
    await ticks(8)
    var center: Vector3i = controller.plan.get("center", Vector3i.ZERO)
    result(center != Vector3i.ZERO and game.world.is_simulation_active(center.x, center.z)
        and controller.views.is_empty() and controller.local_name().is_empty() and exclude_brota(),
        "zero lotes e nenhum foco antes de chegar ao salão, apesar de simulação do terreno ativa")
    if not result(await walk_passage(RUST_ROUTE), "personagem chega pela passagem natural só caminhando, sem voar ou editar"):
        await finish_rust()
        return
    var no_reference: Array[String] = []
    if not result(await wait_for_rust(controller, no_reference), "Galerias Ferruginosas entram na cena só perto; há decoração e nome"):
        await finish_rust()
        return
    await ticks(8)
    result(controller.region == RUST_REGION and exclude_brota(),
        "galeria ferruginosa sem arena da Dona Brota e sem duelo automático")
    result(by_chunk_unique(controller) and not controller.is_processing(),
        "uma malha por chunk decorado ativo, nenhuma duplicata nem processamento contínuo do controlador")
    result(supported_walls(controller), "sítios no ar e cardinalmente presos às paredes existentes")
    result(await walk_passage(WALL_ROUTE), "jogador chega à parede decorada por dois degraus naturais, sem teleporte")
    check_geometry(controller)
    await test_visual_does_not_edit_world(controller)
    await examine_mining_and_unload(controller)
    await check_brota_theme()
    await finish_rust()
