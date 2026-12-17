extends "res://tools/check_barao_arena_plan.gd"
## Testa o XZ do cue e a projeção CPU da câmera. Não rasteriza, não
## modifica voxels e não joga um duelo. Só a direção +Z é a arena natural;
## as outras três usam a mesma água como controles de orientação.

const Boss = preload("res://scripts/entities/barao_boss.gd")
const Encounter = preload("res://scripts/systems/barao_encounter.gd")
const WEST := Vector3(821.5, 8.001, -44.5)
const EAST := Vector3(827.5, 8.001, -44.5)
const SWIM := Vector3(823.5, 7.13, -45.5)
const EPS := 0.00013
var _world: Node3D
var _observer: Node3D
var _encounter: Node3D
var _actor: Node3D
var _target: ProbeTarget
var _cue: MeshInstance3D
var _notice := {}
var _wave := {}


class ProbeTarget extends Node3D:
    var stats = null
    var body := Body.new()
    var creative := false
    var spectator := false
    var hits := 0

    func take_damage(_amount: float, _source: Vector3, _impulse: float) -> void:
        hits += 1


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfil XDG descartável sob /tmp.")
        quit(1)
        return
    root.size = Vector2i(1280, 720)
    root.content_scale_size = Vector2i(1280, 720)
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    center = Network.center(REGION.x, REGION.y, SEED)
    lake = Plan.plan(gen, REGION)
    make_chunks(gen, gen)
    _world = world_for_stream()
    for key: Vector2i in all_keys:
        install(_world, key, true)
    check(drain(_world).x >= 0 and _world.get_block(824, 8, -42) == Ids.GRAVEL,
        "Lagos (6,-1), água real estabilizada e cascalho assentado")
    var arena := Arena.resolve(_world, lake)
    if not check(arena.get("boss") == BOSS and arena.get("pedestal") == ALTAR,
            "arena natural aceita no lago da seed de referência"):
        _world.free()
        quit(1)
        return

    var original := _hash(_world)
    _observer = load("res://scripts/player/player_controller.gd").new()
    _observer.set("world", _world)
    root.add_child(_observer)
    _observer.set_physics_process(false)
    _observer.set_process_input(false)
    _observer.set_process_unhandled_input(false)
    (_observer.get("camera") as Camera3D).fov = 75.0
    _target = ProbeTarget.new()
    root.add_child(_target)
    _encounter = Encounter.new()
    _encounter.position = Vector3(-3, 2, 5)
    _encounter.rotation.y = -0.41
    root.add_child(_encounter)

    check(stands(Vector3i(WEST.floor()), _world.chunks) and stands(Vector3i(EAST.floor()), _world.chunks)
        and _wet(SWIM, 7), "observadores reais: bordas oeste e leste secas e margem lateral na água")
    await _exercise(arena, true)
    var rotated := arena.duplicate(true)
    rotated.lane_offsets = [0.0]
    for axis: Vector3 in [Vector3.FORWARD, Vector3.RIGHT, Vector3.LEFT]:
        rotated.lane_axis = axis
        if axis == Vector3.FORWARD:
            rotated.wave_from = arena.wave_to
            rotated.wave_to = arena.wave_from
        else:
            var middle := Vector3(824.5, 8.0, -46.5)
            rotated.wave_from = middle - axis
            rotated.wave_to = middle + axis
        await _exercise(rotated, false)
    check(original == _hash(_world), "cue, câmeras e raios não alteram nenhum voxel")

    _encounter.free()
    _target.free()
    _observer.free()
    _world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Barão câmera/geometria: %d verificações, %d falhas. Nenhum framebuffer medido." % [checks, failures])
    quit(int(failures > 0))


func _exercise(a: Dictionary, natural: bool) -> void:
    var axis: Vector3 = a.lane_axis
    var from: Vector3 = a.wave_from
    var to: Vector3 = a.wave_to
    var water_y := floori(from.y - 0.05)
    var top := float(water_y) + Ids.water_height(Ids.WATER)
    var span := from.distance_to(to)
    var width := minf(float(a.half_width), Boss.HALF_WIDTH_LIMIT)
    var depth := Boss.WAVE_HALF_DEPTH
    var start := Vector3(from.x, top, from.z) - axis * depth
    _target.position = Vector3((from.x + to.x) * 0.5, float(water_y) - 0.95, (from.z + to.z) * 0.5)
    _target.hits = 0
    _notice.clear()
    _spawn(a)
    _actor.call("_physics_process", 0.10)
    _cue = _encounter.get("warning")
    var recorded: bool = _notice.get("start") == start and _notice.get("axis") == axis \
        and is_equal_approx(float(_notice.get("length", -1.0)), span + 2.0 * depth) \
        and is_equal_approx(float(_notice.get("width", -1.0)), width)
    if not check(recorded and is_instance_valid(_cue) and _cue.visible,
            "%s: sinal real marca a pista e suas duas pontas 0,30 m além dos centros" % axis):
        _dispose_actor()
        return
    var along := span + 2.0 * depth
    var notice := _vertices(0.0)
    var future := _vertices(1.0)
    var mesh_a: ArrayMesh = _cue.mesh
    var fixed := _cue.global_transform
    var ink: ShaderMaterial = _cue.material_override
    var code := ink.shader.code
    var heat := _warning_geometry(notice, start, axis, width, along, water_y)
    var future_heat := _warning_geometry(future, start, axis, width, along, water_y)
    check(heat and future_heat and notice.size() == 24 * 3 and _motion_ok(notice, future, axis, along),
        "%s: envelope XZ no ataque, chevrons avançam por dentro, corredores vizinhos sem marca" % axis)

    if natural:
        check("if (!crest)" in code and "VERTEX.z += UV.x * travel * arrow_shift" in code
            and "discard" not in code and "depth_test_disabled" not in code
            and "depth_draw_never" not in code and "ALPHA" not in code,
            "transparência do aviso é abertura da malha, não discard ou desligamento de profundidade")
        var water := _water_gaps(notice, start, axis, width, along, water_y)
        var future_water := _water_gaps(future, start, axis, width, along, water_y)
        check(water > 0.68 and future_water > 0.68,
            "água real sem geometria de aviso em %.1f%%→%.1f%% das amostras regulares" % [100.0 * water, 100.0 * future_water])
        check(_dry_egress(notice),
            "VoxelBody percorre as duas saídas secas; toda a largura fica sem trilho ou chevron")
        _camera_matrix(notice, start, axis, width, along)
        _occlusion(start + axis * (along * 0.30) + _right(axis) * width * 0.93, "aviso")
        await create_timer(0.33).timeout
        var progress := float(ink.get_shader_parameter("travel"))
        check(progress > 0.0 and progress < 1.0 and _cue.visible and _cue.mesh == mesh_a
            and _cue.global_transform == fixed
            and _motion_ok(notice, _vertices(progress), axis, along, progress),
            "relógio real mexe só nos chevrons mantendo o retângulo do aviso fixo")

    var last := -INF
    var events := 0
    var good := true
    var tested_center := false
    var crest_mesh: ArrayMesh
    for _tick in 32:
        _wave.clear()
        _actor.call("_physics_process", 0.10)
        if _wave.is_empty():
            if _actor.get("phase") == &"exposed":
                break
            continue
        var c: Vector3 = _wave.center
        var travel := (c - start).dot(axis) - depth
        var crest := _vertices()
        if crest_mesh == null:
            crest_mesh = _cue.mesh
        good = good and _cue.mesh == crest_mesh and crest_mesh != mesh_a and crest.size() == 6 * 3
        good = good and _wave.axis == axis and is_equal_approx(_wave.width, width)
        good = good and is_equal_approx(_wave.depth, depth) and absf(float(_wave.progress) - travel / span) < EPS
        good = good and (ink.get_shader_parameter("crest") == true)
        good = good and (events == 0 or (travel > last + EPS and travel - last <= depth * 2.0 + EPS))
        good = good and (c - (start + axis * (travel + depth))).length() < EPS
        good = good and absf(c.y - top) < EPS and travel >= -EPS and travel <= span + EPS
        good = good and _bounds_match(crest, c, axis, width, -depth, depth, true)
        good = good and _crest_coverage(crest, c, axis, width, depth, water_y)
        if not tested_center and travel >= span * 0.43:
            check(_hit_boundary(crest, c, axis, width, depth, travel),
                "%s: bordas instantâneas XZ da crista concordam com a checagem original de golpe" % axis)
            if natural:
                check(_dry_egress(crest), "as saídas secas continuam inteiras sem crista")
                _crest_cameras(crest, c)
                _occlusion(c + Vector3.UP * 0.07, "crista")
            tested_center = true
        last = travel
        events += 1
    check(good and tested_center and events >= 5 and is_equal_approx(last, span) and _target.hits == 1,
        "%s: %d cristas até %.2fm, sem vazios entre avanços nem segunda tentativa de dano" % [axis, events, span])
    check(not _cue.visible and _actor.get("phase") == &"exposed", "%s: fim da onda limpa a indicação" % axis)
    _dispose_actor()


func _spawn(a: Dictionary) -> void:
    _actor = Boss.new()
    root.add_child(_actor)
    _actor.global_position = a.boss
    _actor.call("configure", _world, a.bounds, _target, null, a)
    _actor.set_physics_process(false)
    _encounter.set("boss", _actor)
    _encounter.set("_awake", true)
    _actor.telegraph.connect(Callable(_encounter, "_on_telegraph").bind(_actor))
    _actor.telegraph.connect(_record_notice)
    _actor.crest_advanced.connect(Callable(_encounter, "_on_crest").bind(_actor))
    _actor.crest_advanced.connect(_record_wave)
    _actor.cleared.connect(Callable(_encounter, "_clear_wave").bind(_actor))


func _dispose_actor() -> void:
    _encounter.set("boss", null)
    _actor.free()


func _record_notice(start: Vector3, axis: Vector3, length: float, width: float, _duration: float) -> void:
    _notice = {"start": start, "axis": axis, "length": length, "width": width}


func _record_wave(crest_center: Vector3, axis: Vector3, width: float, depth: float, progress: float) -> void:
    _wave = {"center": crest_center, "axis": axis, "width": width, "depth": depth, "progress": progress}


func _vertices(preview_at: float = -1.0) -> PackedVector3Array:
    var out := PackedVector3Array()
    if _cue.mesh == null or _cue.mesh.get_surface_count() != 1:
        return out
    var ink: ShaderMaterial = _cue.material_override
    var arrays: Array = _cue.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    if vertices.size() != uvs.size():
        return out
    var crest: bool = ink.get_shader_parameter("crest") == true
    var progress := preview_at if preview_at >= 0.0 else float(ink.get_shader_parameter("travel"))
    for i in ids:
        var local := vertices[i]
        if not crest:
            local.z += uvs[i].x * progress * float(ink.get_shader_parameter("arrow_shift"))
        out.append(_cue.global_transform * local)
    return out


func _motion_ok(before: PackedVector3Array, after: PackedVector3Array, axis: Vector3,
        length: float, progress: float = 1.0) -> bool:
    if before.size() != 72 or after.size() != before.size():
        return false
    var arrays: Array = _cue.mesh.surface_get_arrays(0)
    var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var ids: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var moved := 0
    for i in after.size():
        var delta := after[i] - before[i]
        var expected := axis * length * 0.135 * progress * uvs[ids[i]].x
        if delta.distance_to(expected) > EPS:
            return false
        moved += int(delta.length() > EPS)
    return moved == 48


func _right(axis: Vector3) -> Vector3:
    return Vector3(axis.z, 0.0, -axis.x)


func _bounds_match(tris: PackedVector3Array, origin: Vector3, axis: Vector3, width: float,
        near: float, far: float, crest: bool) -> bool:
    if tris.is_empty():
        return false
    var low := Vector3.INF
    var high := -Vector3.INF
    for p in tris:
        var d := p - origin
        var local := Vector3(d.dot(_right(axis)), d.y, d.dot(axis))
        low = low.min(local)
        high = high.max(local)
    return absf(low.x + width) < EPS and absf(high.x - width) < EPS \
        and absf(low.z - near) < EPS and absf(high.z - far) < EPS \
        and absf(low.y - 0.029) < EPS and high.y <= (0.143 if crest else 0.033)


func _warning_geometry(tris: PackedVector3Array, origin: Vector3, axis: Vector3, width: float,
        length: float, water_y: int) -> bool:
    if not _bounds_match(tris, origin, axis, width, 0.0, length, false):
        return false
    var side := _right(axis)
    for t in range(1, 20):
        var f := float(t) / 20.0
        for sign_: float in [-1.0, 1.0]:
            var cross := origin + axis * length * f
            var p := cross + side * width * sign_ * 0.93
            if not _wet(p, water_y) or not _painted(tris, p):
                return false
            if _painted(tris, cross + side * width * sign_ * 1.038):
                return false
            for shoulder: float in [0.70, 1.0, 1.30]:
                var next := cross + side * shoulder * sign_
                if _painted(tris, next):
                    return false
    for within in [0.013, 0.985]:
        if not _painted(tris, origin + axis * length * within):
            return false
    return true


func _dry_egress(tris: PackedVector3Array) -> bool:
    for route in [
        [Vector3i(821, 8, -44), Vector3i(820, 7, -44)],
        [Vector3i(827, 8, -44), Vector3i(828, 7, -44)],
    ]:
        if not _walk(_world, route[0], [route[1]]):
            return false
        var a := Vector3(route[0]) + Vector3(0.5, 0.0, 0.5)
        var b := Vector3(route[1]) + Vector3(0.5, 0.0, 0.5)
        for step in 21:
            var feet := a.lerp(b, float(step) / 20.0)
            for s: float in [-0.30, 0.0, 0.30]:
                if _painted(tris, feet + Vector3(0.0, 0.0, s)):
                    return false
    return true


func _water_gaps(tris: PackedVector3Array, origin: Vector3, axis: Vector3, width: float,
        length: float, y: int) -> float:
    var unobstructed := 0
    var count := 0
    for j in 44:
        for i in 22:
            var x := (2.0 * (float(i) + 0.5) / 22.0 - 1.0) * width
            var z := length * (float(j) + 0.5) / 44.0
            var p := origin + _right(axis) * x + axis * z
            if not _wet(p, y):
                return 0.0
            unobstructed += int(not _painted(tris, p))
            count += 1
    return float(unobstructed) / float(count)


func _crest_coverage(tris: PackedVector3Array, c: Vector3, axis: Vector3, width: float,
        depth: float, y: int) -> bool:
    for x: float in [-1.035, -0.99, -0.44, 0.0, 0.44, 0.99, 1.035]:
        for z: float in [-1.035, -0.99, -0.44, 0.0, 0.44, 0.99, 1.035]:
            var p := c + _right(axis) * width * x + axis * depth * z
            var inside := absf(x) < 1.0 and absf(z) < 1.0
            if _painted(tris, p) != inside or (inside and not _wet(p, y)):
                return false
    return true


func _hit_boundary(tris: PackedVector3Array, c: Vector3, axis: Vector3, width: float,
        depth: float, travel: float) -> bool:
    var saved := _target.position
    var hits_before := _target.hits
    var hit_before: bool = _actor.get("_connected")
    var same := true
    # Igualar posições anterior e atual delimita a crista instantânea;
    # os ticks acima provam a união varrida, que evita túneis entre quadros.
    for v: Vector2 in [Vector2(-0.99, 0.99), Vector2(0.99, -0.99), Vector2(1.02, 0.0),
            Vector2(-1.02, 0.0), Vector2(0.0, 1.02), Vector2(0.0, -1.02)]:
        var p := c + _right(axis) * v.x * width + axis * v.y * depth
        p.y = saved.y
        var expected: bool = absf(v.x) < 1.0 and absf(v.y) < 1.0
        _target.position = p
        _target.hits = 0
        _actor.set("_connected", false)
        _actor.call("_try_hit", travel, travel)
        same = same and _wet(p, floori(c.y)) and (_target.hits == 1) == expected and _painted(tris, p) == expected
    _target.position = saved
    _target.hits = hits_before
    _actor.set("_connected", hit_before)
    return same


func _painted(tris: PackedVector3Array, p: Vector3) -> bool:
    var q := Vector2(p.x, p.z)
    for i in range(0, tris.size(), 3):
        var a := Vector2(tris[i].x, tris[i].z)
        var b := Vector2(tris[i + 1].x, tris[i + 1].z)
        var c := Vector2(tris[i + 2].x, tris[i + 2].z)
        if Geometry2D.point_is_inside_triangle(q, a, b, c):
            return true
    return false


func _wet(p: Vector3, y: int) -> bool:
    return _world.get_block(floori(p.x), y, floori(p.z)) == Ids.WATER


func _camera_matrix(tris: PackedVector3Array, start: Vector3, axis: Vector3, width: float, span: float) -> void:
    var aim := start + axis * span * 0.50 + Vector3.UP * 0.029
    for feet: Vector3 in [WEST, EAST, SWIM]:
        var all_modes := true
        var holes := PackedInt32Array()
        var edges := PackedInt32Array()
        for mode in 3:
            var camera := _aim(feet, aim, mode)
            var hole := 0
            var edge := 0
            for j in range(1, 20):
                var z := span * float(j) / 20.0
                for x: float in [-0.94, -0.02, 0.94]:
                    var p := start + axis * z + _right(axis) * x * width + Vector3.UP * 0.029
                    if not _visible(camera, p):
                        continue
                    if _painted(tris, p):
                        edge += int(absf(x) > 0.33)
                    else:
                        hole += int(_wet(p, floori(start.y)))
            all_modes = all_modes and camera.get_viewport().get_visible_rect().size == Vector2(1280, 720)
            all_modes = all_modes and hole >= 3 and edge >= 4
            holes.append(hole)
            edges.append(edge)
        print("BARÃO CAMERA aviso de ", feet, " aberturas 1P/trás/frente=", holes, " trilhos=", edges)
        check(all_modes, "%s: três câmeras projetam trilhos e aberturas sobre água livre" % feet)


func _crest_cameras(tris: PackedVector3Array, c: Vector3) -> void:
    for feet: Vector3 in [WEST, EAST, SWIM]:
        var modes := true
        var widths := PackedFloat32Array()
        for mode in 3:
            var camera := _aim(feet, c + Vector3.UP * 0.05, mode)
            var box := Rect2()
            var on_screen := 0
            for p in tris:
                if _visible(camera, p):
                    var screen := camera.unproject_position(p)
                    box = Rect2(screen, Vector2.ZERO) if on_screen == 0 else box.expand(screen)
                    on_screen += 1
            modes = modes and on_screen >= 6 and minf(box.size.x, box.size.y) > 5.0
            widths.append(minf(box.size.x, box.size.y))
        print("BARÃO CAMERA crista de ", feet, " menor lado 1P/trás/frente px=", widths)
        check(modes, "%s: crista separada e projetada nas três câmeras do jogo" % feet)


func _occlusion(point: Vector3, phase_: String) -> void:
    var occluded := false
    for x in range(815, 834):
        if occluded:
            break
        for z in range(-55, -35):
            if occluded:
                break
            for y in range(6, 14):
                var cell := Vector3i(x, y, z)
                if not stands(cell, _world.chunks):
                    continue
                var camera := _aim(Vector3(cell) + Vector3(0.5, 0.001, 0.5), point, 0)
                var ray := point - camera.global_position
                if _on_screen(camera, point):
                    var hit: Dictionary = _world.raycast(camera.global_position, ray, ray.length() - 0.04, true)
                    if not hit.is_empty() and firm(hit.id):
                        occluded = true
                        break
    check(occluded, "rocha real intercepta a linha de visão (%s) com projeção ainda dentro da tela" % phase_)


func _aim(feet: Vector3, target: Vector3, mode: int) -> Camera3D:
    _observer.global_position = feet
    var aim: Vector3 = target - Vector3(_observer.call("eye_position"))
    if mode == 2:
        aim = -aim
    _observer.rotation.y = atan2(-aim.x, -aim.z)
    var head: Node3D = _observer.get("head")
    head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
    _observer.set("camera_view", mode)
    _observer.call("_update_camera")
    return _observer.get("camera")


func _on_screen(camera: Camera3D, p: Vector3) -> bool:
    return not camera.is_position_behind(p) and camera.get_viewport().get_visible_rect().has_point(camera.unproject_position(p))


func _visible(camera: Camera3D, p: Vector3) -> bool:
    if not _on_screen(camera, p):
        return false
    var d := p - camera.global_position
    return _world.raycast(camera.global_position, d, d.length() - 0.016, true).is_empty()
