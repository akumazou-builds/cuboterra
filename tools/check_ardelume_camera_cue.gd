extends "res://tools/check_ardelume_arena_plan.gd"
## Reconstrói a geometria deformada no vertex shader e a projeta pelas
## câmeras reais. Não lê framebuffer, mede rasterização ou joga uma luta.

const Boss = preload("res://scripts/entities/ardelume_boss.gd")
const Encounter = preload("res://scripts/systems/ardelume_encounter.gd")
const DIRECTION_EPS := 0.00008
const OBSERVER := Vector3i(-98, 14, 560)
var _world: Node3D
var _actor: Node3D
var _player: Node3D
var _encounter: Node3D
var _cue: MeshInstance3D
var _arena: Dictionary
var _advance := {}
var _announced := {}


func run() -> void:
    if not ProjectSettings.globalize_path("user://").begins_with("/tmp/"):
        push_error("Use perfis XDG descartáveis sob /tmp.")
        quit(1)
        return
    root.size = Vector2i(1280, 720)
    root.content_scale_size = Vector2i(1280, 720)
    var gen := Terrain.new(SEED, 1.0, false, 2, 1)
    var chamber := Furnaces.plan(gen, ROOM)
    if not check(not chamber.is_empty(), "Fornalhas naturais (-1,4) na seed de referência"):
        quit(1)
        return
    center = chamber.center
    make_chunks(gen, gen)
    _world = world_for_stream()
    for key: Vector2i in all_keys:
        install(_world, key, true)
    check(drain(_world).x >= 0, "patamar seco após gravidade e ativação reais")
    _arena = Arena.resolve(_world, chamber)
    if not check(_arena.get("boss") == BOSS and _arena.get("fan_axis") == Vector3.LEFT
            and _arena.attack_positions.size() == 2 and stands(OBSERVER, _world.chunks),
            "arena, eixo oeste, dois flancos e ponto de observação secos"):
        _world.free()
        quit(1)
        return

    var hash_before := _hash(_world)
    _player = load("res://scripts/player/player_controller.gd").new()
    _player.set("world", _world)
    root.add_child(_player)
    _player.set_physics_process(false)
    _player.set_process_input(false)
    _player.set_process_unhandled_input(false)
    (_player.get("camera") as Camera3D).fov = 75.0
    _park_on_flank()
    _encounter = Encounter.new()
    _encounter.position = Vector3(9, 3, -4)
    _encounter.rotation.y = 0.38
    root.add_child(_encounter)
    _actor = Boss.new()
    root.add_child(_actor)
    _actor.global_position = _arena.boss
    _actor.call("configure", _world, _arena.bounds, _player, null, _arena)
    _actor.set_physics_process(false)
    _encounter.set("boss", _actor)
    _encounter.set("_awake", true)
    _actor.telegraph.connect(Callable(_encounter, "_on_telegraph").bind(_actor))
    _actor.telegraph.connect(_record_warning)
    _actor.sweep_advanced.connect(Callable(_encounter, "_on_sweep").bind(_actor))
    _actor.sweep_advanced.connect(_record_advance)
    _actor.cleared.connect(Callable(_encounter, "_clear_fan").bind(_actor))
    _actor.call("_physics_process", 0.10)
    _cue = _encounter.get("warning")
    if check(is_instance_valid(_cue) and _cue.visible and _actor.get("phase") == &"windup",
            "aviso do ator real cria o leque no controlador sob pai deslocado e rotacionado"):
        await _witness()
    check(hash_before == _hash(_world), "teste e aviso não editam voxels, biomas ou altura")
    _encounter.set("boss", null)
    _actor.free()
    _encounter.free()
    _player.free()
    _world.free()
    root.get_node("Sfx").stop_playback()
    await create_timer(0.15).timeout
    print("Ardelume câmera/geometria: %d verificações, %d falhas. Nenhum framebuffer medido." % [checks, failures])
    quit(int(failures > 0))


func _witness() -> void:
    var signal_origin: Vector3 = _arena.fan_origin
    var signal_axis: Vector3 = _arena.fan_axis
    var reach: float = _arena.fan_range
    var angle: float = _arena.fan_half_angle
    var ink: ShaderMaterial = _cue.material_override
    var code := ink.shader.code
    check(_announced.get("origin") == signal_origin and _announced.get("axis") == signal_axis
        and is_equal_approx(float(_announced.get("reach", -1.0)), reach)
        and is_equal_approx(float(_announced.get("angle", -1.0)), angle),
        "sinal real de alerta publica origem, eixo, raio e ângulo do patamar")
    check("depth_test_disabled" not in code and "depth_draw_never" not in code
        and "sin(angle)" in code and "cos(angle)" in code and "mix(radius_in, radius_out, UV.y)" in code,
        "vertex shader usa UVs e raios anunciados; material preserva profundidade")
    check("ground = VERTEX.xz;" in code and "dot(ground, ground) < radius_in * radius_in" in code,
        "shader fornece recorte radial interno para a crista")
    var warning_mesh: ArrayMesh = _cue.mesh
    var warning := _decode(signal_origin, signal_axis, 0.0, reach, angle, false)
    var original_pose := _cue.global_transform
    var width := _test_warning_area(warning, reach, angle)
    check(warning.size() == 32 * 3 and width, "malha do aviso cobre o envelope inteiro e nenhum dos dois flancos")
    check(_test_warning_rim(warning, reach, angle),
        "UV interpolado confirma friso claro nas duas laterais e arco final, não no miolo")
    _camera_views(warning, reach, "aviso")
    _test_occlusion(_at_fan(reach * 0.92, 0.0), "aviso")
    var start_travel := float(ink.get_shader_parameter("travel"))
    await create_timer(0.30).timeout
    check(float(ink.get_shader_parameter("travel")) > start_travel and _cue.mesh == warning_mesh
        and _cue.global_transform == original_pose
        and _decode(signal_origin, signal_axis, 0.0, reach, angle, false) == warning,
        "progresso do aviso muda material sem deslocar raio, ângulo ou um vértice")

    var crest_mesh: ArrayMesh
    var last := 0.0
    var steps := 0
    var matched := true
    var projection_done := false
    _park_on_flank()
    for _i in 32:
        _advance.clear()
        _actor.call("_physics_process", 0.10)
        if _advance.is_empty():
            if _actor.get("phase") == &"exposed":
                break
            continue
        steps += 1
        var inner: float = _advance.inner
        var outer: float = _advance.outer
        var wave := _decode(signal_origin, signal_axis, inner, outer, angle, true)
        if crest_mesh == null:
            crest_mesh = _cue.mesh
        var reported: bool = (
            _advance.origin == signal_origin and _advance.axis == signal_axis
            and is_equal_approx(_advance.angle, angle) and is_equal_approx(_advance.progress, outer / reach)
            and is_equal_approx(float(ink.get_shader_parameter("travel")), outer / reach)
        )
        matched = matched and reported and warning_mesh != crest_mesh and _cue.mesh == crest_mesh
        matched = matched and _cue.global_transform == original_pose and wave.size() == 192 * 3
        matched = matched and outer > last and outer <= reach + DIRECTION_EPS
        matched = matched and is_equal_approx(inner, maxf(0.0, outer - Boss.FRONT_WIDTH))
        var coverage := _test_crest_area(wave, inner, outer, angle)
        if not coverage or wave.size() != 192 * 3 or not reported:
            print("ARDELUME step ", steps, " coverage=", coverage, " wave=", wave.size(), " uniform=", reported)
        matched = matched and coverage
        if not projection_done and inner > reach * 0.56:
            _camera_views(wave, outer, "crista")
            _test_occlusion(_at_fan((inner + outer) * 0.5, 0.0), "crista")
            _park_on_flank()
            projection_done = true
        last = outer
    print("ARDELUME crista: ", steps, " avanços; raio final ", last, " (anunciado ", reach, ")")
    check(matched and projection_done and steps >= 10 and is_equal_approx(last, reach),
        "crista avança a cada sinal dentro da mesma origem, ângulo e intervalo radial físicos")
    check(not _cue.visible and _actor.get("phase") == &"exposed",
        "fim da varredura retira a indicação real antes de expor a guarda")


func _record_warning(origin: Vector3, axis: Vector3, reach: float, angle: float, _duration: float) -> void:
    _announced = {"origin": origin, "axis": axis, "reach": reach, "angle": angle}


func _record_advance(origin: Vector3, axis: Vector3, inner: float, outer: float, angle: float, progress: float) -> void:
    _advance = {"origin": origin, "axis": axis, "inner": inner, "outer": outer, "angle": angle,
        "progress": progress}


func _park_on_flank() -> void:
    _player.global_position = _arena.attack_positions[0] + Vector3.UP * 0.001


func _decode(origin: Vector3, axis: Vector3, inner: float, outer: float, angle: float,
        crest: bool) -> PackedVector3Array:
    var result := PackedVector3Array()
    if not _cue.visible or _cue.mesh == null or _cue.mesh.get_surface_count() != 1:
        return result
    var sm: ShaderMaterial = _cue.material_override
    if not is_equal_approx(float(sm.get_shader_parameter("radius_in")), inner) \
            or not is_equal_approx(float(sm.get_shader_parameter("radius_out")), outer) \
            or not is_equal_approx(float(sm.get_shader_parameter("half_angle")), angle) \
            or (sm.get_shader_parameter("crest") == true) != crest \
            or not _cue.global_basis.z.is_equal_approx(axis) or not _cue.global_basis.y.is_equal_approx(Vector3.UP):
        return result
    var arrays: Array = _cue.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uvs: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var box: AABB = _arena.bounds
    var local_box := _cue.custom_aabb.grow(DIRECTION_EPS)
    if uvs.size() != vertices.size() or indices.is_empty():
        return result
    var outside_vertex := false
    for i in indices:
        var uv := uvs[i]
        var theta := (uv.x * 2.0 - 1.0) * angle
        var r := lerpf(inner, outer, uv.y)
        var local := Vector3(sin(theta) * r, vertices[i].y, cos(theta) * r)
        var global := _cue.global_transform * local
        # Avaliação independente dos pontos por rotação em torno do eixo
        # físico anunciado, não pela matriz fornecida pelo overlay.
        var expected := origin + axis.rotated(Vector3.UP, theta) * r
        var diff := global - expected
        outside_vertex = outside_vertex or uv.x < 0.0 or uv.x > 1.0 or uv.y < 0.0 or uv.y > 1.0
        outside_vertex = outside_vertex or Vector2(diff.x, diff.z).length() > DIRECTION_EPS
        outside_vertex = outside_vertex or diff.y <= 0.02 or diff.y > 0.17
        outside_vertex = outside_vertex or not box.has_point(global) or not local_box.has_point(local)
        result.append(global)
    return PackedVector3Array() if outside_vertex else result


func _test_warning_area(tris: PackedVector3Array, reach: float, angle: float) -> bool:
    var valid := not tris.is_empty()
    # Envelope antes de qualquer descarte de pigmento no fragment shader.
    for r in [0.08, 0.28, 0.55, 0.81, 0.97, 1.026]:
        for arm in [-1.045, -0.99, -0.47, 0.0, 0.47, 0.99, 1.045]:
            valid = valid and _painted_xz(tris, _at_fan(reach * r, angle * arm)) == (r < 1.0 and absf(arm) < 1.0)
    return valid and _flanks_clear(tris)


func _test_warning_rim(tris: PackedVector3Array, reach: float, angle: float) -> bool:
    var data: Array = _cue.mesh.surface_get_arrays(0)
    var uvs: PackedVector2Array = data[Mesh.ARRAY_TEX_UV]
    var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
    if indices.size() != tris.size():
        return false
    var band := clampf(reach * 0.038, 0.085, 0.22)
    var rside := reach * 0.68
    var rim_side := angle - band * 0.55 / rside
    for sample in [
        Vector3(reach - band * 0.55, 0.0, 1.0), Vector3(rside, rim_side, 1.0),
        Vector3(rside, -rim_side, 1.0), Vector3(reach * 0.58, 0.0, 0.0),
    ]:
        var point := _at_fan(sample.x, sample.y)
        var uv := _find_uv(tris, point, uvs, indices)
        if uv.x < 0.0:
            return false
        var local := _cue.to_local(point)
        var lateral := minf(uv.x, 1.0 - uv.x) * 2.0 * angle * Vector2(local.x, local.z).length()
        var edge := minf(lateral, (1.0 - uv.y) * reach) / band
        if sample.z > 0.0 and (edge < 0.29 or edge >= 0.89):
            return false
        if sample.z == 0.0 and edge < 1.0:
            return false
    return true


func _find_uv(tris: PackedVector3Array, p: Vector3, uv: PackedVector2Array,
        indices: PackedInt32Array) -> Vector2:
    var q := Vector2(p.x, p.z)
    for i in range(0, tris.size(), 3):
        var a := Vector2(tris[i].x, tris[i].z)
        var b := Vector2(tris[i + 1].x, tris[i + 1].z) - a
        var c := Vector2(tris[i + 2].x, tris[i + 2].z) - a
        var det := b.cross(c)
        if absf(det) < 0.0000001:
            continue
        var wb := (q - a).cross(c) / det
        var wc := b.cross(q - a) / det
        var wa := 1.0 - wb - wc
        if minf(wa, minf(wb, wc)) >= -0.00001:
            return uv[indices[i]] * wa + uv[indices[i + 1]] * wb + uv[indices[i + 2]] * wc
    return -Vector2.ONE


func _test_crest_area(tris: PackedVector3Array, inner: float, outer: float, angle: float) -> bool:
    var thickness := outer - inner
    var valid := not tris.is_empty()
    for r in [-0.09, 0.10, 0.50, 0.90, 1.09]:
        if inner == 0.0 and r < 0.0:
            continue
        for arm in [-1.05, -0.99, -0.5, 0.0, 0.50, 0.99, 1.05]:
            var painted := _painted_xz(tris, _at_fan(inner + thickness * r, angle * arm))
            valid = valid and painted == (r >= 0.0 and r <= 1.0 and absf(arm) < 1.0)
    # Corda interna do polígono é discretamente aquém do limite circular.
    # Cobrimos essa faixa por vértices e deixamos o recorte ao fragmento.
    var max_sagitta := inner * (1.0 - cos(angle / 32.0))
    if max_sagitta > 0.00007:
        var probe := _at_fan(inner - max_sagitta * 0.5, angle / 32.0)
        var local := _cue.to_local(probe)
        # O triângulo de fato contém este testemunho; o teste de raio no
        # shader, não o fan tessellado, é que o retira do lado seguro.
        valid = valid and _painted_xz(tris, probe) and Vector2(local.x, local.z).length_squared() < inner * inner
    return valid and max_sagitta < 0.001 and _flanks_clear(tris)


func _at_fan(radius: float, angle: float) -> Vector3:
    var origin: Vector3 = _arena.fan_origin
    var axis: Vector3 = _arena.fan_axis
    return origin + axis.rotated(Vector3.UP, angle) * radius + Vector3.UP * 0.031


func _flanks_clear(tris: PackedVector3Array) -> bool:
    for flank: Vector3 in _arena.attack_positions:
        for i in 8:
            var offset := Vector3.RIGHT.rotated(Vector3.UP, float(i) * TAU / 8.0) * 0.30
            if not _clear_for_body(flank, _arena) or _painted_xz(tris, flank + offset):
                return false
    return true


func _painted_xz(tris: PackedVector3Array, p: Vector3) -> bool:
    var at_ := Vector2(p.x, p.z)
    for i in range(0, tris.size(), 3):
        var a := Vector2(tris[i].x, tris[i].z)
        var b := Vector2(tris[i + 1].x, tris[i + 1].z)
        var c := Vector2(tris[i + 2].x, tris[i + 2].z)
        if absf((b - a).cross(c - a)) > 0.0000001 and Geometry2D.point_is_inside_triangle(at_, a, b, c):
            return true
    return false


func _camera_views(tris: PackedVector3Array, reach: float, label: String) -> void:
    var aim := _at_fan(float(_arena.fan_range) * 0.61, 0.0)
    for mode in 3:
        var camera := _aim(OBSERVER, aim, mode)
        var on_screen := not tris.is_empty()
        var screen := PackedVector2Array()
        for p: Vector3 in tris:
            on_screen = on_screen and not camera.is_position_behind(p)
            screen.append(camera.unproject_position(p))
        var arc_metrics := Rect2()
        var fringe := 0
        for a in [-0.98, -0.49, 0.0, 0.49, 0.98]:
            var edge := _at_fan(reach * 0.99, float(_arena.fan_half_angle) * a)
            var px := camera.unproject_position(edge)
            arc_metrics = Rect2(px, Vector2.ZERO) if fringe == 0 else arc_metrics.expand(px)
            fringe += 1
            on_screen = on_screen and _visible(camera, edge)
        var flank_visible := 0
        for flank: Vector3 in _arena.attack_positions:
            var point := flank + Vector3.UP * 0.03
            if not _visible(camera, point):
                continue
            flank_visible += 1
            var px := camera.unproject_position(point)
            for i in range(0, screen.size(), 3):
                on_screen = on_screen and not Geometry2D.point_is_inside_triangle(
                    px, screen[i], screen[i + 1], screen[i + 2])
        print("ARDELUME CAMERA ", label, " ", mode, " arco_px=", arc_metrics.size, " flank=", flank_visible)
        check(on_screen and flank_visible == 2 and arc_metrics.size.x > 70.0 and arc_metrics.size.y > 4.0,
            "%s em câmera %d (1280×720): arco e ambos os flancos separados no plano projetado" % [label, mode])


func _test_occlusion(point: Vector3, label: String) -> void:
    var rock := false
    for x in range(-103, -85):
        if rock:
            break
        for z in range(553, 568):
            if rock:
                break
            for y in range(12, 19):
                var cell := Vector3i(x, y, z)
                if not stands(cell, _world.chunks):
                    continue
                var camera := _aim(cell, point, 0)
                var ray := point - camera.global_position
                if not camera.is_position_behind(point) and camera.get_viewport().get_visible_rect().has_point(
                    camera.unproject_position(point)) and not _world.raycast(
                        camera.global_position, ray, ray.length() - 0.04, true).is_empty():
                    rock = true
                    break
    check(rock, "face real de rocha intercepta a linha de visão (%s) mesmo com projeção dentro da tela" % label)


func _aim(cell: Vector3i, target: Vector3, mode: int) -> Camera3D:
    _player.global_position = _feet(cell)
    var aim: Vector3 = target - Vector3(_player.call("eye_position"))
    if mode == 2:
        aim = -aim
    _player.rotation.y = atan2(-aim.x, -aim.z)
    var head: Node3D = _player.get("head")
    head.rotation.x = atan2(aim.y, Vector2(aim.x, aim.z).length())
    _player.set("camera_view", mode)
    _player.call("_update_camera")
    return _player.get("camera")


func _visible(camera: Camera3D, p: Vector3) -> bool:
    if camera.is_position_behind(p) or not camera.get_viewport().get_visible_rect().has_point(camera.unproject_position(p)):
        return false
    var d := p - camera.global_position
    return _world.raycast(camera.global_position, d, d.length() - 0.016, true).is_empty()
