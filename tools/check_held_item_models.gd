extends SceneTree
## Audita todos os itens Criativos no rig real, sem alegar renderização em janela.
## Distância/colisão usa caixas AABB; sobreposição e frustum são alertas, não imagem.
const Ids = preload("res://scripts/core/ids.gd")
const ItemDB = preload("res://scripts/systems/item_database.gd")
const Blocks = preload("res://scripts/voxel/block_database.gd")
const Atlas = preload("res://scripts/voxel/texture_atlas.gd")

const MOUNTS := ["_held_first_person", "_left_view_item", "_held_world", "_left_world_item"]

var checks := 0
var issues: Array[String] = []
var atlas: Image
var player: Node3D
var camera: Camera3D
var bindings: Array[MeshInstance3D] = []
var profiles: Dictionary = {}
var geometry := {"flat": [], "cube_proxy": [], "solid": [], "out_of_scale": [], "very_sparse": []}
var clipping := {"first_offscreen": [], "first_overlap": [], "third_overlap": [], "loose_grip": []}


func _initialize() -> void:
    _run.call_deferred()


func _audit(ok: bool, label: String) -> void:
    checks += 1
    if not ok:
        issues.append(label)
        printerr("FAIL ", label)


func _world_ready() -> bool:
    return (is_instance_valid(current_scene) and current_scene.scene_file_path == "res://scenes/game_world.tscn"
        and bool(current_scene.get("started")))


func _wait() -> bool:
    var deadline := Time.get_ticks_msec() + 25000
    while Time.get_ticks_msec() < deadline:
        if _world_ready():
            return true
        await process_frame
    return false


func _mesh_profile(mesh: Mesh, id: int) -> Dictionary:
    var rid := mesh.get_rid()
    if profiles.has(rid):
        return profiles[rid]
    var valid_faces := 0
    var visible_faces := 0
    var solid_samples := 0
    var samples := 0
    var verts_total := 0
    # O modelo em miniatura usa o material da peça vestida, com seis faces.
    var source: Image = atlas
    if ItemDB.armor_piece(id)>=0:
        source = preload("res://scripts/player/worn_armor.gd").material_for(id).albedo_texture.get_image()
    var atlas_size := Vector2(source.get_size())
    var structurally_valid := mesh.get_surface_count() > 0
    for surface in range(mesh.get_surface_count()):
        var arrays := mesh.surface_get_arrays(surface)
        var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
        var index: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        if index.is_empty():
            index.resize(points.size())
            for i in range(points.size()):
                index[i] = i
        if points.is_empty() or uv.size() != points.size() or index.size() % 3 != 0:
            structurally_valid = false
            continue
        verts_total += points.size()
        for i in range(0, index.size(), 3):
            var a := index[i]
            var b := index[i + 1]
            var c := index[i + 2]
            if mini(a, mini(b, c)) < 0 or maxi(a, maxi(b, c)) >= points.size():
                structurally_valid = false
                continue
            if not points[a].is_finite() or not points[b].is_finite() or not points[c].is_finite():
                structurally_valid = false
                continue
            if ((points[b] - points[a]).cross(points[c] - points[a])).length_squared() < 0.00000000001:
                continue
            valid_faces += 1
            var solid := 0
            # Barycêntricas internas cobrem o tile que a face efetivamente usa.
            for x in range(1, 9):
                for y in range(1, 10 - x):
                    var u := float(x) / 10.0
                    var v := float(y) / 10.0
                    var coord := uv[a] * u + uv[b] * v + uv[c] * (1.0 - u - v)
                    if not coord.is_finite() or coord.x < 0 or coord.x > 1 or coord.y < 0 or coord.y > 1:
                        structurally_valid = false
                        continue
                    var p := Vector2i(coord * atlas_size)
                    if p.x >= 0 and p.x < source.get_width() and p.y >= 0 and p.y < source.get_height():
                        solid += int(source.get_pixelv(p).a >= 0.5)
                        samples += 1
            solid_samples += solid
            visible_faces += int(solid > 0)
    var result := {"valid": structurally_valid, "faces": valid_faces, "visible_faces": visible_faces,
        "verts": verts_total, "opacity_sample": float(solid_samples) / maxi(1, samples)}
    profiles[rid] = result
    return result


func _distance(a: AABB, b: AABB) -> float:
    var diff := Vector3(
        maxf(0.0, maxf(a.position.x - b.end.x, b.position.x - a.end.x)),
        maxf(0.0, maxf(a.position.y - b.end.y, b.position.y - a.end.y)),
        maxf(0.0, maxf(a.position.z - b.end.z, b.position.z - a.end.z)))
    return diff.length()


func _grip_gap(item: MeshInstance3D) -> float:
    var wrist := item.get_parent()
    if not is_instance_valid(wrist):
        return INF
    for child in wrist.get_children():
        if child != item and child is MeshInstance3D and child.mesh != null:
            return _distance(item.transform * item.get_aabb(), child.transform * child.get_aabb())
    return INF


func _viewport_bounds(item: MeshInstance3D) -> Rect2:
    var bounds := item.get_aabb()
    var rect := Rect2()
    var began := false
    for bit in range(8):
        var corner := bounds.get_endpoint(bit)
        var world := item.to_global(corner)
        if camera.is_position_behind(world):
            continue
        var point := camera.unproject_position(world)
        if not point.is_finite():
            continue
        if not began:
            rect = Rect2(point, Vector2.ZERO)
            began = true
        else:
            rect = rect.expand(point)
    return rect


func _overlap(a: MeshInstance3D, b: MeshInstance3D) -> bool:
    var first := a.global_transform * a.get_aabb()
    var second := b.global_transform * b.get_aabb()
    return first.intersection(second).get_volume() > 0.0001


func _check_id(id: int) -> void:
    var label := "%d %s" % [id, ItemDB.item_name(id)]
    player.call("set_held_item", id)
    player.call("set_left_item", id)
    for hand in range(2):
        player.call("set_active_hand", hand)
        for mode in range(3):
            var expected_view := mode == 0
            _audit(int(player.get("camera_view")) == mode, "%s modo de câmera" % label)
            for i in range(bindings.size()):
                var item := bindings[i]
                var slot_name: String = MOUNTS[i]
                _audit(is_instance_valid(item) and item.mesh != null, "%s sem malha em %s" % [label, slot_name])
                if item.mesh == null:
                    continue
                _audit(item.position.is_finite() and item.rotation.is_finite() and item.global_position.is_finite(),
                    "%s pose não finita em %s" % [label, slot_name])
                _audit(item.is_visible_in_tree() == (expected_view == (i < 2)),
                    "%s visibilidade no modo %d em %s" % [label, mode, slot_name])
                var signature := _mesh_profile(item.mesh,id)
                _audit(signature.valid and signature.faces > 0 and signature.visible_faces > 0,
                    "%s malha vazia, invisível ou UV inválido em %s" % [label, slot_name])
            if hand == 0 and mode == 0 and bindings[0].mesh != null and bindings[1].mesh != null:
                if _overlap(bindings[0], bindings[1]):
                    clipping.first_overlap.append(id)
                var viewport := root.get_visible_rect()
                if not viewport.intersects(_viewport_bounds(bindings[0])) or not viewport.intersects(_viewport_bounds(bindings[1])):
                    clipping.first_offscreen.append(id)
            if hand == 0 and mode == 1 and bindings[2].mesh != null and bindings[3].mesh != null:
                if _overlap(bindings[2], bindings[3]):
                    clipping.third_overlap.append(id)
            player.call("cycle_camera")
    if bindings[0].mesh == null:
        return
    var signature := _mesh_profile(bindings[0].mesh,id)
    var size := bindings[0].get_aabb().size*bindings[0].scale.abs()
    if minf(size.x, minf(size.y, size.z)) < 0.001:
        geometry.flat.append(id)
    elif signature.verts == 24 and is_equal_approx(size.x, size.y) and is_equal_approx(size.y, size.z) \
            and ItemDB.is_block(id) and Blocks.shape_of(id) != Blocks.SHAPE_CUBE:
        geometry.cube_proxy.append(id)
    else:
        geometry.solid.append(id)
    if maxf(size.x, maxf(size.y, size.z)) > 0.85 or maxf(size.x, maxf(size.y, size.z)) < 0.14:
        geometry.out_of_scale.append(id)
    if float(signature.opacity_sample) < 0.12:
        geometry.very_sparse.append(id)
    for item: MeshInstance3D in bindings:
        if item.mesh != null and _grip_gap(item) > 0.055:
            clipping.loose_grip.append(id)
            break


func _run() -> void:
    var disposable := OS.get_environment("XDG_DATA_HOME").simplify_path()
    var userdata := ProjectSettings.globalize_path("user://").simplify_path()
    if OS.get_name()=="Windows":
        disposable = OS.get_environment("APPDATA").replace("\\","/").simplify_path()
    var safe := disposable.begins_with("/tmp/") or (OS.get_name()=="Windows" and "/qa/perf/data-" in disposable)
    if not safe or not userdata.begins_with(disposable + "/"):
        printerr("Use um perfil temporário de QA no Windows ou XDG_DATA_HOME isolado em /tmp.")
        quit(2)
        return
    # Medição exclusivamente do rig. Não iniciar o playback da faixa em Dummy.
    root.get_node("Sfx").stop_playback()
    var saves := root.get_node("SaveManager")
    var game := root.get_node("Game")
    var id: String = saves.create_world("QA modelos e pegadas", 1557406479, Ids.MODE_CREATIVE, 0, 2)
    if id.is_empty() or not game.start_world(id) or not await _wait():
        printerr("FAIL não foi possível abrir o mundo descartável")
        quit(1)
        return
    atlas = Atlas.get_image()
    player = current_scene.get("player")
    camera = player.get("camera")
    for field: String in MOUNTS:
        bindings.append(player.get(field))
    player.set("frozen", true)
    player.set_physics_process(false)
    current_scene.get("interaction").set_physics_process(false)
    player.call("_update_camera")
    var ids: Array = ItemDB.creative_list()
    for id_to_test: int in ids:
        _check_id(id_to_test)
    player.call("set_held_item", Ids.AIR)
    player.call("set_left_item", Ids.AIR)
    _audit(bindings.all(func(item: MeshInstance3D) -> bool: return item.mesh == null),
        "mãos vazias liberam as quatro malhas")
    _audit(geometry.flat.is_empty(), "nenhum item do Criativo voltou à malha plana")
    for profile in geometry:
        print("MODELOS ", profile, " n=", geometry[profile].size(), " ids=", geometry[profile])
    for candidate in clipping:
        print("HEURÍSTICA ", candidate, " n=", clipping[candidate].size(), " ids=", clipping[candidate])
    print("Itens seguráveis: %d IDs · %d verificações de rig · %d alertas obrigatórios" % [ids.size(), checks, issues.size()])
    quit(int(not issues.is_empty()))
