extends "res://tools/check_dona_brota_scene.gd"
## QA da cena em Sobrevivência/Pacífico. Tudo depois de definir a primeira
## posição de cada mundo descartável é controlado com teclas e mira reais.
## Sem teleporte, alteração direta de terreno, ou teste de tela/áudio.
const LumeliaBag = preload("res://scripts/player/inventory.gd")
const NearbyCrystal = preload("res://tools/check_crystal_cathedral_scene.gd")
const LUMELIA_THEME := &"lumelia"
const LUMELIA_TITLE := "Jardins de Lumélia"
const LUMELIA_REGION := Vector2i(-4,2)
const LUMELIA_ROUTE: Array[Vector3i] = [
    Vector3i(-483,11,321), Vector3i(-482,11,321), Vector3i(-481,11,321),
    Vector3i(-480,10,321), Vector3i(-479,10,321), Vector3i(-478,10,321),
    Vector3i(-477,9,321), Vector3i(-476,9,321), Vector3i(-475,9,321),
    Vector3i(-474,9,321), Vector3i(-473,9,321), Vector3i(-472,9,321),
    Vector3i(-471,9,321), Vector3i(-470,9,321),
]
const EDIT_SUPPORT := Vector3i(-470,8,323)
const LUMELIA_APPROACH_SUPPORT: Array[Vector3i] = [Vector3i(-470,9,321)]
const NEIGHBOR_ROUTE: Array[Vector3i] = NearbyCrystal.CRYSTAL_ROUTE
const NEIGHBOR_THEME := &"crystal"
const NEIGHBOR_TITLE := "Catedrais de Cristal"
const NEIGHBOR_REGION := Vector2i(-4,3)

var lumelia_completed := false
var teleported_count := 0
var checked_edit := false
var monitored_box := AABB()
var noticed_edits: Array[Vector3i] = []


func lumelia_tp(_p: Vector3) -> void:
    teleported_count += 1


func lumelia_block_changed(pos: Vector3i, old_id: int, new_id: int) -> void:
    if old_id != new_id and monitored_box.has_point(Vector3(pos) + Vector3.ONE * 0.5):
        noticed_edits.append(pos)


func open_lumelia_world(path: Array[Vector3i], title: String) -> bool:
    var saves := root.get_node("SaveManager")
    world_id = saves.create_world(title, SEED, Ids.MODE_SURVIVAL, 0, 4)
    if world_id.is_empty() or path.is_empty():
        return false
    var meta: Dictionary = saves.load_meta(world_id)
    var spawn := feet(path.front())
    var bag := LumeliaBag.new()
    if bag.add_item(Ids.PICK_IRON,1) != 0 or bag.add_item(Ids.STONE,1) != 0:
        return false
    meta["player"] = {"pos": [spawn.x,spawn.y,spawn.z], "flying":false, "inventory":bag.serialize()}
    if not saves.save_meta(world_id,meta) or not await open_scene():
        return false
    game.player.teleported.connect(lumelia_tp)
    game.world.block_changed.connect(lumelia_block_changed)
    return true


func walk_lumelia(path: Array[Vector3i], first := 0, reverse := false) -> bool:
    if path.is_empty():
        return false
    var total := path.size()
    for s in range(first,total):
        var i := total - 1 - s if reverse else s
        var p := path[i]
        if not await visit(feet(p),0.25,200):
            print("LUMÉLIA trecho travado ", i, " de ", game.player.global_position, " para ", p)
            return false
        if absf(game.player.global_position.y - float(p.y)) > 1.22:
            print("LUMÉLIA piso incorreto ", game.player.global_position, " alvo=", p)
            return false
    await ticks(12)
    var goal := feet(path.front() if reverse else path.back())
    var at: Vector3 = game.player.global_position
    return at.distance_to(goal) < 0.49 and game.player.body.on_floor and not game.player.in_water         and not game.player.flying and not game.stats.dead


func wait_lumelia(controller: Node3D, theme: StringName, region: Vector2i, title: String,
        expected: Array[String], loop := 340) -> bool:
    for i in loop:
        var signature := lumelia_sites(controller)
        if controller.theme == theme and controller.region == region and controller.local_name() == title                 and (not signature.is_empty() if expected.is_empty() else signature == expected):
            return true
        await physics_frame
    print("LUMÉLIA trecho sem layout: jogador=", game.player.global_position, " tema=", controller.theme,
        " região=", controller.region, " nome=", controller.local_name())
    return false


func lumelia_sites(controller: Node3D, except_support := Vector3i(0,-1,0)) -> Array[String]:
    var output: Array[String] = []
    for key: Vector2i in controller.views:
        var view: MeshInstance3D = controller.views[key]
        if not is_instance_valid(view) or view.is_queued_for_deletion() or not view.visible:
            continue
        for site: Dictionary in controller.sites_by_chunk.get(key, []):
            if site.support_cell != except_support:
                output.append("%s/%s:%s=%s:%s" % [key,site.cell,site.support_cell,site.variant,site.get("kind",-1)])
    output.sort()
    return output


func no_lumelia_encounter() -> bool:
    if is_instance_valid(game.mobs.encounter_actor):
        return false
    for slot: String in ["mine_encounter", "dona_brota_encounter", "vitral_encounter", "barao_encounter",
            "ferrum_encounter", "ardelume_encounter", "odran_encounter"]:
        var c: Variant = game.get(slot)
        if is_instance_valid(c) and is_instance_valid(c.get("boss")):
            return false
    return not is_instance_valid(game.odran_ritual.pedestal)


func lights_in_lumelia() -> Array[int]:
    var ids: Array[int] = []
    for n: Node in game.find_children("*","Light3D",true,false):
        if not n.is_queued_for_deletion():
            ids.append(n.get_instance_id())
    ids.sort()
    return ids


func block_lumelia(cell: Vector3i) -> int:
    return game.world.get_block(cell.x,cell.y,cell.z)


func scene_hud_has(text: String) -> bool:
    for node: Node in game.hud._msg_box.get_children():
        if node is Label and not node.is_queued_for_deletion() and text in node.text:
            return true
    return false


func check_lumelia_mesh(controller: Node3D) -> void:
    var instances := {}
    var on_anchor := true
    var one_per_chunk := true
    var no_geometry_collision := true
    var drawable := true
    var vertices_in_box := true
    var vertices_total := 0
    var site_total := 0
    var max_height := 0.0
    var material_seen := false
    var kinds := {}
    for key: Vector2i in controller.views:
        var view: MeshInstance3D = controller.views[key]
        var shape := view.mesh as ArrayMesh if is_instance_valid(view) else null
        if shape == null or shape.get_surface_count() != 1:
            drawable = false
            continue
        var origin := Vector3i(key.x << 4,0,key.y << 4)
        var id := view.get_instance_id()
        one_per_chunk = one_per_chunk and view.get_parent() == controller and view.visible             and not instances.has(id) and Vector2i(key.x >> 3,key.y >> 3) == LUMELIA_REGION             and game.world.is_simulation_active(origin.x,origin.z) and view.position.is_equal_approx(Vector3(origin))
        instances[id] = true
        drawable = drawable and not view.is_processing() and not view.is_physics_processing()
        var mat := shape.surface_get_material(0) as StandardMaterial3D
        if is_instance_valid(mat):
            material_seen = material_seen or mat.vertex_color_use_as_albedo
        drawable = drawable and is_instance_valid(mat) and mat.vertex_color_use_as_albedo \
            and not mat.emission_enabled and mat.albedo_texture == null \
            and view.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        var boxes: Array[AABB] = []
        for site: Dictionary in controller.sites_by_chunk.get(key,[]):
            var c: Vector3i = origin + site.cell
            var support: Vector3i = site.support_cell
            var dependencies: Array = site.dependencies
            on_anchor = on_anchor and site.support == Vector3i.DOWN and support == c + Vector3i.DOWN                 and game.world.is_solid(support.x,support.y,support.z)                 and block_lumelia(c) == Ids.AIR and block_lumelia(c + Vector3i.UP) == Ids.AIR                 and block_lumelia(c + Vector3i.UP * 2) == Ids.AIR and dependencies.size() == 4                 and support in dependencies and c in dependencies                 and (c + Vector3i.UP) in dependencies and (c + Vector3i.UP * 2) in dependencies
            boxes.append(AABB(Vector3(c),Vector3(1.0,0.87,1.0)).grow(0.002))
            kinds[int(site.get("kind",-1))] = true
            site_total += 1
        var arrays: Array = shape.surface_get_arrays(0)
        var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
        drawable = drawable and not vertices.is_empty() and colors.size() == vertices.size()
        vertices_total += vertices.size()
        for point in vertices:
            var at := view.to_global(point)
            var inside := false
            for box in boxes:
                if box.has_point(at):
                    var center := box.get_center()
                    inside = Vector2(at.x - center.x,at.z - center.z).length() <= 0.438
                    max_height = maxf(max_height,at.y - box.position.y - 0.002)
                    break
            vertices_in_box = vertices_in_box and inside
            if not no_geometry_collision:
                continue
            for player_path: Vector3 in route_positions:
                if absf(at.x - player_path.x) < 0.29 and absf(at.z - player_path.z) < 0.29                         and at.y >= player_path.y and at.y < player_path.y + 1.8:
                    no_geometry_collision = false
                    break
    for child: Node in controller.get_children():
        if not child.is_queued_for_deletion():
            one_per_chunk = one_per_chunk and instances.has(child.get_instance_id())
    result(one_per_chunk and controller.views.size() == controller.sites_by_chunk.size() and site_total > 0
        and controller.views.size() <= 3 and site_total <= 7,
        "só uma malha por chunk decorado ativo, no máximo três lotes e sete sítios")
    result(on_anchor and vertices_in_box and drawable and material_seen and vertices_total > 0 and not kinds.has(-1),
        "malha estática com cor por vértice (sem emissão/textura externa), cada planta contida no apoio seco")
    result(no_geometry_collision and controller.find_children("*","CollisionObject3D",true,false).is_empty()         and controller.find_children("*","Light3D",true,false).is_empty() and not controller.is_processing(),
        "não há corpos de colisão, luz própria, loop do controlador ou planta ocupando a passagem ensaiada")
    print("LUMÉLIA lotes=",controller.views.size()," sítios=",site_total," estilos=",kinds.keys(),
        " vértices=",vertices_total," altura máx=",snappedf(max_height,0.001)," pés amostrados=",route_positions.size())


func lamp_sample(controller: Node3D) -> Dictionary:
    var d := {}
    for key: Vector2i in controller.views:
        var origin := Vector3i(key.x << 4,0,key.y << 4)
        for site: Dictionary in controller.sites_by_chunk.get(key,[]):
            var p: Vector3i = origin + site.cell
            d[p] = [game.world.local_light(p),game.world.emitter_light(p),game.world.allows_hostile_light(p)]
    return d


func verify_lumelia_presentation_only(controller: Node3D) -> void:
    var voxels := {}
    var revision: int = game.world.terrain_revision
    var lamps := lamp_sample(controller)
    var want := lumelia_sites(controller)
    for chunk: Vector2i in controller.views:
        var live = game.world.chunks[chunk]
        voxels[chunk] = [live.blocks.duplicate(),live.modified,live.torches.duplicate()]
    # Esta chamada só muda a apresentação, sem tocar posição do personagem.
    # Não avança física, para não atribuir fluxos naturais ao visual.
    var here: Vector3 = game.player.global_position
    controller._on_player_cell(here + Vector3.UP * 48.0)
    var did_hide: bool = controller.views.is_empty()
    var same_lamps := true
    for p: Vector3i in lamps:
        same_lamps = same_lamps and lamps[p] == [game.world.local_light(p),
            game.world.emitter_light(p),game.world.allows_hostile_light(p)]
    controller._on_player_cell(here)
    var same: bool = game.world.terrain_revision == revision
    for key: Vector2i in voxels:
        var c = game.world.chunks[key]
        same = same and c.blocks == voxels[key][0] and c.modified == voxels[key][1] and c.torches == voxels[key][2]
    result(did_hide and same and lumelia_sites(controller) == want,
        "remontar a apresentação não reescreve bytes/dirty do chunk, não coloca tochas nem muda revisão")
    result(same_lamps and lamp_sample(controller) == lamps,
        "flor/sombra aparente não muda luz real ou autorização de spawn nas células")
    await process_frame


func terrain_lumelia() -> PackedByteArray:
    var voxels := PackedByteArray()
    var first := Vector3i(monitored_box.position)
    var end := Vector3i(monitored_box.end)
    for x in range(first.x,end.x):
        for z in range(first.z,end.z):
            for y in range(first.y,end.y):
                voxels.append(block_lumelia(Vector3i(x,y,z)))
    return voxels


func look_will_hit(point: Vector3, target: Vector3i) -> bool:
    var eye: Vector3 = game.player.eye_position()
    if eye.distance_to(point) >= game.interaction.REACH - 0.10:
        return false
    var ray: Dictionary = game.world.raycast(eye,eye.direction_to(point),game.interaction.REACH)
    return ray.get("pos") == target


func pick_stone_anchor(controller: Node3D) -> Dictionary:
    var eye_y: float = game.player.eye_position().y
    for key: Vector2i in controller.views:
        for site: Dictionary in controller.sites_by_chunk.get(key,[]):
            var support: Vector3i = site.support_cell
            if support != EDIT_SUPPORT or block_lumelia(support) != Ids.STONE or not game.world.is_solid(support.x,support.y-1,support.z):
                continue
            if eye_y < float(support.y) + 1.2 or planar(game.player.global_position,
                    Vector3(support) + Vector3(0.5,0.0,0.5)) < 0.80:
                continue
            var overhead := Vector3(support) + Vector3(0.50,0.97,0.50)
            if look_will_hit(overhead,support):
                return {"support":support,"point":overhead,"basis":support + Vector3i.DOWN}
    return {}


func mine_support_by_input(anchor: Dictionary) -> bool:
    var support: Vector3i = anchor.support
    look_at_point(anchor.point)
    await ticks(2)
    if game.interaction.target.get("pos") != support:
        return false
    Input.action_press("attack")
    for i in 220:
        await physics_frame
        if block_lumelia(support) == Ids.AIR:
            break
    Input.action_release("attack")
    await ticks(3)
    return block_lumelia(support) == Ids.AIR


func restore_support_by_input(anchor: Dictionary) -> bool:
    var basis: Vector3i = anchor.basis
    var face := Vector3(basis) + Vector3(0.50,0.97,0.50)
    if not look_will_hit(face,basis):
        # De longe o raio baixo bate primeiro no piso íntegro. Ande até
        # a célula firme à borda, sem pisar dentro do furo ou na planta.
        var lip: Vector3i = anchor.support + Vector3i.UP + Vector3i(0,0,-1)
        if not game.world.is_solid(lip.x,lip.y-1,lip.z) or not await walk_lumelia([lip]):
            return false
    if not look_will_hit(face,basis):
        var eye: Vector3 = game.player.eye_position()
        print("LUMÉLIA apoio inferior fora da mira em ", eye, " face=", face,
            " alvo observado=", game.world.raycast(eye,eye.direction_to(face),game.interaction.REACH))
        return false
    await press("slot_2")
    look_at_point(face)
    await ticks(2)
    if game.interaction.selected != 1 or game.interaction.target.get("pos") != basis:
        print("LUMÉLIA bloco de reparo/mira inválido: slot=", game.interaction.selected,
            " DDA=", game.interaction.target, " apoio esperado=", basis)
        return false
    await use_at(face)
    if block_lumelia(anchor.support) != Ids.STONE:
        print("LUMÉLIA RMB não repôs apoio ", anchor.support, " id=", block_lumelia(anchor.support))
    return block_lumelia(anchor.support) == Ids.STONE

func edit_lumelia_support(controller: Node3D) -> void:
    if not LUMELIA_APPROACH_SUPPORT.is_empty() and not result(await walk_lumelia(LUMELIA_APPROACH_SUPPORT),
            "chega antes do corte pela passagem natural com mira para o apoio"):
        return
    var anchor := pick_stone_anchor(controller)
    if not result(not anchor.is_empty(), "há apoio natural seco de pedra com mira válida e bloco firme abaixo para o reparo"):
        return
    var support: Vector3i = anchor.support
    await press("slot_1")
    var signature := lumelia_sites(controller)
    var without := lumelia_sites(controller,support)
    var before_mesh := mesh_payloads(controller)
    monitored_box = AABB(Vector3(support - Vector3i(3,2,3)),Vector3(7,8,7))
    noticed_edits.clear()
    var original := terrain_lumelia()
    var revision: int = game.world.terrain_revision
    if not result(await mine_support_by_input(anchor) and game.world.terrain_revision > revision,
            "picareta de ferro minerou exatamente o bloco real de apoio pela mira"):
        return
    for i in 90:
        if not contains_support(controller,support):
            break
        await physics_frame
    if not result(not contains_support(controller,support) and lumelia_sites(controller) == without
            and noticed_edits == [support] and terrain_lumelia() != original,
            "planta perde o apoio e some, sem flutuar, migrar ou mudar outra célula/decoração"):
        return
    if not result(await restore_support_by_input(anchor) and await wait_lumelia(controller,LUMELIA_THEME,
            LUMELIA_REGION,LUMELIA_TITLE,signature), "recolocar uma pedra pelo clique restaura o apoio e a mesma planta"):
        return
    result(noticed_edits == [support,support] and terrain_lumelia() == original and mesh_payloads(controller) == before_mesh,
        "únicas mudanças foram retirar e repor o mesmo apoio; voxel local e payload da malha voltaram idênticos")
    checked_edit = result(await walk_lumelia(LUMELIA_ROUTE,0,true) and controller.views.is_empty()
        and await walk_lumelia(LUMELIA_ROUTE,1) and await wait_lumelia(controller,LUMELIA_THEME,
            LUMELIA_REGION,LUMELIA_TITLE,signature) and mesh_payloads(controller) == before_mesh,
        "após o reparo sai e retorna a pé: mesmas plantas, mesmas malhas e nenhuma duplicata")


func check_lumelia_neighbor() -> bool:
    if NEIGHBOR_ROUTE.is_empty():
        return false
    game._leave_to_menu()
    await scene_changed
    if not result(await open_lumelia_world(NEIGHBOR_ROUTE,"Lumélia QA vizinho"),
            "abre mundo descartável da mesma seed no corredor do salão vizinho"):
        return false
    if not result(await walk_lumelia(NEIGHBOR_ROUTE,1) and await wait_lumelia(game.root_grotto,
            NEIGHBOR_THEME,NEIGHBOR_REGION,NEIGHBOR_TITLE,[]),
            "o salão adjacente anterior mantém tema, nome e decoração ao entrar a pé"):
        return false
    var vitral = game.vitral_encounter
    for i in 180:
        if is_instance_valid(vitral.pedestal):
            break
        await physics_frame
    return result(game.root_grotto.theme != LUMELIA_THEME and is_instance_valid(vitral.pedestal)
        and not is_instance_valid(vitral.boss) and not is_instance_valid(game.mobs.encounter_actor),
        "Catedral vizinha conserva foco do Vitral opcional e não recebe lotes ou boss de Lumélia")


func main_lumelia() -> void:
    if not result(LUMELIA_ROUTE.size() > 3 and await open_lumelia_world(LUMELIA_ROUTE,"Lumélia QA"),
            "mundo descartável abre na galeria natural perto de Lumélia"):
        return
    settings.auto_jump = true
    await ticks(14)
    var c: Node3D = game.root_grotto
    var lights := lights_in_lumelia()
    if not result(c.theme == LUMELIA_THEME and c.region == LUMELIA_REGION and c.views.is_empty()
            and c.local_name().is_empty() and no_lumelia_encounter(),
            "fora da área de ativação a galeria natural não monta lotes, nome ou encontro"):
        return
    if not result(await walk_lumelia(LUMELIA_ROUTE,1)             and await wait_lumelia(c,LUMELIA_THEME,LUMELIA_REGION,LUMELIA_TITLE,[]),
            "entra a pé na galeria seca e ativa somente Jardins de Lumélia"):
        return
    result(scene_hud_has(LUMELIA_TITLE) and lights_in_lumelia() == lights and no_lumelia_encounter(),
        "nome aparece no HUD, sem luz nova ou boss, ao entrar nos Jardins")
    check_lumelia_mesh(c)
    var before := lumelia_sites(c)
    var meshes := mesh_payloads(c)
    var ids := chunk_view_ids(c)
    if not result(await walk_lumelia(LUMELIA_ROUTE,1,true) and c.views.is_empty()
            and c.sites_by_chunk.is_empty() and c.local_name().is_empty(),
            "sai a pé e descarrega as malhas e sítios locais, sem teleporte"):
        return
    if not result(await walk_lumelia(LUMELIA_ROUTE,1) and await wait_lumelia(c,LUMELIA_THEME,
            LUMELIA_REGION,LUMELIA_TITLE,before),
            "reentrada a pé restaura os mesmos apoios e variantes"):
        return
    var after := chunk_view_ids(c)
    var fresh := after.size() == ids.size()
    for id in ids:
        fresh = fresh and not after.has(id)
    result(fresh and mesh_payloads(c) == meshes and teleported_count == 0,
        "lotes novos sem duplicação, mesmos vértices, normais, cores e índices")
    await verify_lumelia_presentation_only(c)
    await edit_lumelia_support(c)
    if not result(checked_edit and await check_lumelia_neighbor(),
            "ensaio passou pela edição/reparo de apoio e checou o salão adjacente"):
        return
    lumelia_completed = true


func run() -> void:
    var data := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var user := ProjectSettings.globalize_path("user://").simplify_path()
    if not data.begins_with("/tmp/") or not user.begins_with(data.trim_suffix("/") + "/"):
        push_error("Use XDG_DATA_HOME novo sob /tmp; nunca use mundos reais.")
        quit(1)
        return
    settings = root.get_node("Settings")
    await main_lumelia()
    stop_motion()
    Input.action_release("attack")
    result(lumelia_completed and teleported_count == 0, "fixture completou o fluxo e não teletransportou o jogador")
    if is_instance_valid(game):
        game.queue_free()
        await process_frame
    root.get_node("Sfx").stop_playback()
    await create_timer(0.14).timeout
    print("Jardins de Lumélia na cena: ",failures," falhas")
    quit(int(failures != 0))
