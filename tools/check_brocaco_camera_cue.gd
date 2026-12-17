extends "res://tools/check_silent_lake_water.gd"
## Projeção geométrica no PlayerController, não um framebuffer. Um roteiro
## de poses, sem combate, compara os mesmos modelos e raios antes/depois.
## --record-ab mede a assinatura na revisão anterior, em cópia descartável.

const Mine = preload("res://scripts/voxel/mine_builder.gd")
const Boss = preload("res://scripts/entities/brocaco.gd")
const Visual = preload("res://scripts/entities/brocaco_visual.gd")
const MINE_REGION := Vector2i(-2, 2)
const REACH := 5.0
const EPS := 0.00010
# Brocaço anterior, visual SHA-256 61b75a22300ee51d… no Godot 4.7.2.
const AB_BASELINE := "6ff22b65ebed44ae077a3a7787a80ad230017008efc976d1d9b2c0a219f1d8ab"
const SCRIPTS := [
    [&"idle", 0.0, 0.0, 5],
    [&"windup", 0.15, 0.0, 4],
    [&"windup", 0.50, 0.0, 8],
    [&"windup", 1.0, 0.0, 7],
    [&"charge", 0.50, 0.8, 9],
    [&"stunned", 0.65, 0.0, 11],
]
var _world: Node3D
var _player: Node3D
var _actor: Node3D
var _model: Node3D
var _lamp: MeshInstance3D
var _drill: Node3D
var _parts: Array[Node] = []
var _solid_triangles := PackedVector3Array()
var _solid_owners: Array[StringName] = []
var _feet_front: Array[Vector3i] = []
var _ab := PackedInt32Array()


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfis XDG descartáveis sob /tmp.")
        quit(1)
        return
    root.size = Vector2i(1280, 720)
    root.content_scale_size = Vector2i(1280, 720)
    var layout := Mine.encounter_layout(SEED, MINE_REGION)
    if not check(not layout.is_empty(), "Mina do Sino Partido (-2,2), seed de referência"):
        quit(1)
        return
    center = layout.arena
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    make_chunks(gen, gen)
    _world = world_for_stream()
    for key: Vector2i in all_keys:
        install(_world, key, true)
    var feet := _feet(center)
    feet.y = float(center.y)
    _feet_front = [center + Vector3i(0, 0, 3), center + Vector3i(1, 0, 4)]
    if not check(drain(_world).x >= 0 and _world.get_block(center.x, center.y - 1, center.z) == Ids.POLISHED_STONE
            and stands(_feet_front[0], _world.chunks) and stands(_feet_front[1], _world.chunks),
            "arena polida real e duas posições firmes de combate"):
        _world.free()
        quit(1)
        return
    _player = load("res://scripts/player/player_controller.gd").new()
    _player.set("world", _world)
    root.add_child(_player)
    _player.set_physics_process(false)
    _player.set_process_input(false)
    _player.set_process_unhandled_input(false)
    _player.global_position = _feet(_feet_front[0])
    (_player.get("camera") as Camera3D).fov = 75.0

    _actor = Boss.new()
    _model = Visual.new()
    root.add_child(_actor)
    _actor.global_position = feet
    # Orientação para a aproximação sul, igual em todas as poses e no A/B.
    _actor.look_at(feet + Vector3.BACK)
    var arena := AABB(feet - Vector3(4.65, 0.0, 4.65), Vector3(9.3, 3.0, 9.3))
    var target_zone := AABB(feet - Vector3(5.5, 0.25, 5.5), Vector3(11.0, 3.35, 11.0))
    _actor.call("configure", _world, arena, _player, _model, target_zone)
    _actor.set_physics_process(false)
    _lamp = _model.get("_lamp")
    _drill = _model.get("_drill")
    _parts = _model.find_children("*", "MeshInstance3D", true, false)
    var before := "--record-ab" in OS.get_cmdline_user_args()
    if check(_parts.size() == 8 and is_instance_valid(_lamp) and is_instance_valid(_drill),
            "modelo mantém oito peças; visor e broca ancorados no original"):
        _exercise(before)

    _actor.free()
    _player.free()
    _world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.10).timeout
    print("Brocaço câmera/geometria: %d verificações, %d falhas. Nenhum framebuffer medido." % [checks, failures])
    quit(int(failures > 0))


func _exercise(before: bool) -> void:
    var old_matrix := _actor.global_transform
    var reference_box := AABB(Vector3(-0.345, 0.0605, -0.384), Vector3(0.69, 0.079, 0.036))
    check(_lamp.mesh.get_aabb().is_equal_approx(reference_box), "caixa local original cobre dois olhos, sem ampliar o visor")
    var ink := _lamp.material_override as ShaderMaterial
    if not before:
        if not check(ink != null, "material do visor presente"):
            return
        var code := ink.shader.code
        check("VERTEX.x" in code and "VERTEX.y" in code and code.count("VERTEX") == 2
            and "abs(VERTEX.x) - 0.215" in code and "VERTEX.y - 0.0605" in code
            and "depth_test_disabled" not in code and "depth_draw_never" not in code
            and "discard" not in code and "ALPHA" not in code,
            "coordenadas locais espelhadas, sem deformar vértice ou ignorar profundidade")
    var fills := PackedFloat32Array()
    for i in SCRIPTS.size():
        var item: Array = SCRIPTS[i]
        for _tick in int(item[3]):
            _model.call("set_pose", 1.0 / 60.0, item[2], item[0], item[1])
        var bounds_ := _collect_pose()
        var rays := _drill_rays(bounds_, item[0])
        check(rays and _actor.global_transform == old_matrix,
            "%s %.2f: interseções da broca/torso e controles de erro na mesma pose" % [item[0], item[1]])
        if before:
            continue
        var mode := int(ink.get_shader_parameter("cue_mode"))
        var progress := float(ink.get_shader_parameter("cue_fill"))
        var expected_mode: int = [0, 1, 1, 1, 2, 3][i]
        var expected_fill: float = [0.0, 1.0 / 12.0, 0.5, 1.0, 0.0, 0.0][i]
        fills.append(progress)
        check(mode == expected_mode and is_equal_approx(progress, expected_fill),
            "%s %.2f: uniforme correto sem variar as caixas do modelo" % [item[0], item[1]])
        if i in [3, 4, 5]:
            _project_phase(mode)
    var h := HashingContext.new()
    h.start(HashingContext.HASH_SHA256)
    h.update(_ab.to_byte_array())
    var signature := h.finish().hex_encode()
    print("BROCA A/B assinatura da geometria e dos raios: ", signature, " inteiros=", _ab.size(), " fills=", fills)
    if not before:
        check(signature == AB_BASELINE, "A/B de seis poses: caixa total, triângulos e distâncias/erros idênticos à base")
        _look_away_control()
        _wall()


func _collect_pose() -> AABB:
    var shell := AABB()
    var first := true
    var inverse := _actor.global_transform.affine_inverse()
    _solid_triangles.clear()
    _solid_owners.clear()
    for n: MeshInstance3D in _parts:
        var arr: Array = n.mesh.surface_get_arrays(0)
        var vertices: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
        var order: Variant = arr[Mesh.ARRAY_INDEX]
        var transform_ := inverse * n.global_transform
        _ab.append(vertices.size())
        for p in vertices:
            var relative := transform_ * p
            shell = AABB(relative, Vector3.ZERO) if first else shell.expand(relative)
            first = false
            _append_vector(relative)
        if n == _lamp:
            continue
        if order is PackedInt32Array and not order.is_empty():
            for _j in range(0, order.size(), 3):
                _solid_owners.append(n.get_parent().name)
            for j: int in order:
                _solid_triangles.append(n.global_transform * vertices[j])
        else:
            for _j in range(0, vertices.size(), 3):
                _solid_owners.append(n.get_parent().name)
            for v in vertices:
                _solid_triangles.append(n.global_transform * v)
    _append_vector(shell.position)
    _append_vector(shell.size)
    return shell


func _append_vector(p: Vector3) -> void:
    # Quantização de 0,5 mm separa uma alteração de geometria de arredondamento.
    _ab.append(roundi(p.x * 2000.0))
    _ab.append(roundi(p.y * 2000.0))
    _ab.append(roundi(p.z * 2000.0))


func _drill_rays(shell: AABB, phase: StringName) -> bool:
    var node := _drill.get_child(0) as MeshInstance3D
    var local := node.mesh.get_aabb()
    var mid := local.get_center()
    var hit_count := 0
    var miss_count := 0
    var sane := true
    for cell in _feet_front:
        _player.global_position = _feet(cell)
        var eye: Vector3 = _player.call("eye_position")
        for sample: Vector3 in [mid, Vector3(0.0, 0.0, local.position.z),
                mid + Vector3(0.08, 0.08, 0.0), mid + Vector3(1.9, 0.0, 0.0), mid + Vector3.UP * 1.6]:
            var aim := node.to_global(sample)
            var ray := (aim - eye).normalized()
            var wall: Dictionary = _world.raycast(eye, ray, REACH, true)
            var limit := minf(REACH, float(wall.get("dist", REACH)))
            var end := eye + ray * limit
            var expected: Variant = local.intersects_segment(node.to_local(eye), node.to_local(end))
            var mesh_distance := eye.distance_to(node.to_global(expected)) if expected is Vector3 else -1.0
            var drill: float = _model.call("drill_hit_distance", eye, end)
            var actual: float = _actor.call("raycast_distance", eye, ray, limit)
            var body_box := AABB(_actor.global_position - Vector3(Boss.BODY_RADIUS, 0.0, Boss.BODY_RADIUS),
                Vector3(2.0 * Boss.BODY_RADIUS, Boss.BODY_HEIGHT, 2.0 * Boss.BODY_RADIUS))
            var body_at: Variant = body_box.intersects_segment(eye, end)
            var body_dist := eye.distance_to(body_at) if body_at is Vector3 else -1.0
            var expected_hit := drill if body_dist < 0.0 or (drill >= 0.0 and drill < body_dist) else body_dist
            sane = sane and absf(drill - mesh_distance) < EPS and absf(actual - expected_hit) < EPS
            hit_count += int(drill >= 0.0 and drill < REACH)
            miss_count += int(actual < 0.0)
            _ab.append(roundi(drill * 2000.0))
            _ab.append(roundi(actual * 2000.0))
    print("BROCA envelope ", phase, " ", shell, " mira ", hit_count, " erros ", miss_count)
    return sane and hit_count >= 4 and miss_count >= 2


func _project_phase(mode: int) -> void:
    var aim := _lamp.to_global(Vector3(0.0, 0.10, -0.384))
    var local_front := -_lamp.global_basis.z.normalized()
    for feet in _feet_front:
        for camera_mode in 3:
            var camera := _aim(feet, aim, camera_mode, true)
            var tests := true
            var all_boxes: Array[Rect2] = []
            var guarded := []
            var oblique_stun := mode == 3 and feet == _feet_front[1]
            var min_stroke := INF
            var min_eye := INF
            for side: float in [-1.0, 1.0]:
                var seen := _pixels(camera, side, -1, 0)
                tests = tests and seen.count >= 20
                var box: Rect2 = seen.rect
                min_eye = minf(min_eye, minf(box.size.x, box.size.y))
                all_boxes.append(box)
                var good_strokes := 0
                for stroke in [3, 1, 2][mode - 1]:
                    var segment := _pixels(camera, side, mode, stroke)
                    var stroke_box: Rect2 = segment.rect
                    var size_ := minf(stroke_box.size.x, stroke_box.size.y)
                    if segment.count >= 4 and size_ > 0.60:
                        min_stroke = minf(min_stroke, size_)
                        good_strokes += 1
                    elif oblique_stun and not segment.model_hits.is_empty():
                        guarded.append([side, stroke, segment.count, segment.model_hits])
                    else:
                        tests = false
                tests = tests and good_strokes >= 1
            var front := (camera.global_position - aim).dot(local_front) > 0.0
            print("BROCA CAM ", mode, " ", feet, " vista ", camera_mode, " olhos min_px=", min_eye,
                " traços expostos min_px=", min_stroke, " cobertos pelo modelo=", guarded)
            check(tests and front and not all_boxes[0].intersects(all_boxes[1]) and min_eye > 2.0
                and min_stroke > 0.60 and camera.get_viewport().get_visible_rect().size == Vector2(1280, 720),
                "estado %d, pés %s, câmera %d: olhos separados; %s" % [
                    mode, feet, camera_mode,
                    "autoolcusão oblíqua identificada" if not guarded.is_empty() else "todos os traços projetados"])


func _pixels(camera: Camera3D, side: float, mode: int, stroke: int) -> Dictionary:
    var box := Rect2()
    var count := 0
    var model_hits := {}
    for j in 9:
        for i in 30:
            var u := (float(i) + 0.5) / 30.0
            var v := (float(j) + 0.5) / 9.0
            if not _inside_trace(u, v, mode, stroke):
                continue
            var p := _lamp.to_global(Vector3(side * (0.215 + u * 0.13), 0.0605 + v * 0.079, -0.384))
            if not _inside_camera(camera, p):
                continue
            var clip := _clip(camera.global_position, p)
            if clip != &"":
                if clip != &"voxel":
                    model_hits[clip] = int(model_hits.get(clip, 0)) + 1
                continue
            var px := camera.unproject_position(p)
            box = Rect2(px, Vector2.ZERO) if count == 0 else box.expand(px)
            count += 1
    return {"rect": box, "count": count, "model_hits": model_hits}


func _inside_trace(u: float, v: float, mode: int, stroke: int) -> bool:
    match mode:
        1:
            # Três módulos completamente preenchidos no fim do aviso.
            return floori(u * 3.0) == stroke and fposmod(u * 3.0, 1.0) >= 0.11 \
                and fposmod(u * 3.0, 1.0) < 0.89 and v >= 0.12 and v < 0.88
        2:
            return u >= 0.035 and u < 0.965 and v >= 0.06 and v < 0.94
        3:
            var interval := (u >= 0.075 and u < 0.43) if stroke == 0 else (u >= 0.58 and u < 0.925)
            var diag := 0.70 - 0.40 * u - (0.085 if u >= 0.55 else 0.0)
            return interval and absf(v - diag) < 0.17
    return true


func _clip(origin: Vector3, p: Vector3) -> StringName:
    var ray := p - origin
    if not _world.raycast(origin, ray, ray.length() - 0.008, true).is_empty():
        return &"voxel"
    var end := p - ray.normalized() * 0.0004
    for i in range(0, _solid_triangles.size(), 3):
        if Geometry3D.segment_intersects_triangle(origin, end, _solid_triangles[i],
                _solid_triangles[i + 1], _solid_triangles[i + 2]) != null:
            return _solid_owners[i / 3]
    return &""


func _look_away_control() -> void:
    var aim := _lamp.to_global(Vector3(0.0, 0.10, -0.384))
    var camera := _aim(_feet_front[0], aim, 2, false)
    var front := (camera.global_position - aim).dot(-_lamp.global_basis.z.normalized()) > 0.0
    check(not _inside_camera(camera, aim) or (not front
        and _clip(camera.global_position, _lamp.to_global(Vector3(-0.280, 0.10, -0.384))) != &""
        and _clip(camera.global_position, _lamp.to_global(Vector3(0.280, 0.10, -0.384))) != &""),
        "3P frontal com jogador olhando o chefe não garante a frente do visor: pode ver a carapaça por trás")
    var rear := center + Vector3i(0, 0, -3)
    camera = _aim(rear, aim, 0, true)
    check(stands(rear, _world.chunks) and _inside_camera(camera, aim)
        and _clip(camera.global_position, _lamp.to_global(Vector3(-0.280, 0.10, -0.384))) != &""
        and _clip(camera.global_position, _lamp.to_global(Vector3(0.280, 0.10, -0.384))) != &"",
        "de trás, a carapaça encobre os dois olhos do modelo original")


func _wall() -> void:
    var aim := _lamp.to_global(Vector3(-0.28, 0.10, -0.384))
    var front := -_lamp.global_basis.z.normalized()
    var best := INF
    var witness := {}
    for x in range(center.x - 13, center.x + 14):
        for z in range(center.z + 2, center.z + 15):
            for y in range(center.y - 2, center.y + 4):
                var cell := Vector3i(x, y, z)
                if not stands(cell, _world.chunks):
                    continue
                var camera := _aim(cell, aim, 0, true)
                var r := aim - camera.global_position
                if -r.dot(front) <= 0.0 or r.length() >= best or not _inside_camera(camera, aim):
                    continue
                var hit: Dictionary = _world.raycast(camera.global_position, r, r.length() - 0.03, true)
                if not hit.is_empty() and firm(hit.id) and absi((hit.normal as Vector3i).y) == 0:
                    var bare: float = _actor.call("raycast_distance", camera.global_position, r, r.length() + 0.5)
                    var limited: float = _actor.call("raycast_distance", camera.global_position, r, float(hit.dist))
                    if bare > float(hit.dist) and limited < 0.0:
                        best = r.length()
                        witness = {"wall": hit.pos, "view": cell, "wall_distance": hit.dist, "without_wall": bare}
    print("BROCA parede ", witness)
    check(not witness.is_empty(), "parede real bloqueia o visor enquadrado e corta a seleção do ator antes da carapaça")


func _feet(cell: Vector3i) -> Vector3:
    return Vector3(cell) + Vector3(0.5, 0.001, 0.5)


func _aim(feet: Vector3i, target: Vector3, mode: int, turn_for_front: bool) -> Camera3D:
    _player.global_position = _feet(feet)
    var d: Vector3 = target - Vector3(_player.call("eye_position"))
    if mode == 2 and turn_for_front:
        d = -d
    _player.rotation.y = atan2(-d.x, -d.z)
    var head: Node3D = _player.get("head")
    head.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
    _player.set("camera_view", mode)
    _player.call("_update_camera")
    return _player.get("camera")


func _inside_camera(camera: Camera3D, p: Vector3) -> bool:
    return not camera.is_position_behind(p) and camera.get_viewport().get_visible_rect().has_point(
        camera.unproject_position(p))
