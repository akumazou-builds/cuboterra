extends SceneTree
## Pose de Odran, setor geométrico da coroa e pórtico sem janela ou mundo.
const Visual = preload("res://scripts/entities/odran_visual.gd")
const DT := 1.0 / 60.0
var failures := 0
var fall_finishes := 0


class Actor extends Node3D:
    signal damaged(amount: float)


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _bounds(model: Node3D) -> AABB:
    var clip := AABB()
    var fresh := true
    var inv := model.global_transform.affine_inverse()
    for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        var t := inv * part.global_transform
        var vertices: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        for v in vertices:
            var p := t * v
            clip = AABB(p, Vector3.ZERO) if fresh else clip.expand(p)
            fresh = false
    return clip


func _asset(model: Node3D, twin: Node3D) -> void:
    var one := model.find_children("*", "MeshInstance3D", true, false)
    var two := twin.find_children("*", "MeshInstance3D", true, false)
    var meshes := {}
    var triangles := 0
    var shared := one.size() == 8 and two.size() == one.size()
    var mat: StandardMaterial3D
    for i in mini(one.size(), two.size()):
        var part: MeshInstance3D = one[i]
        var m: ArrayMesh = part.mesh
        meshes[m] = true
        var order: PackedInt32Array = m.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
        triangles += order.size() / 3
        if mat == null:
            mat = m.surface_get_material(0)
        shared = shared and m == two[i].mesh and m.get_surface_count() == 1 and m.surface_get_material(0) == mat
        shared = shared and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    var sigils: PackedColorArray = model._heart.mesh.surface_get_arrays(0)[Mesh.ARRAY_COLOR]
    var distinct := true
    for c: Color in Visual.MARKS:
        distinct = distinct and c in sigils
    _check(shared and distinct and meshes.size() == 6 and triangles <= 900 and not mat.emission_enabled
        and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
        "8 peças, 6 malhas compartilhadas, 6 sigilos e 1 material; %d tris" % triangles)
    _check(not model.is_processing() and not model.is_physics_processing()
        and model.find_children("*", "Light3D", true, false).is_empty()
        and model.find_children("*", "CollisionObject3D", true, false).is_empty(),
        "visual não cria simulação, luz ou colisão")


func _test_pose(model: Node3D, actor: Actor) -> void:
    var hull := _bounds(model)
    for i in 66:
        model.set_pose(DT, &"windup", float(i) / 65.0)
        if i % 4 == 0:
            hull = hull.merge(_bounds(model))
    var stage_one: float = model._torso.position.y
    var before: float = model._guards[0].rotation.y
    _check(before < -0.83 and model._guards[1].rotation.y > 0.83 and stage_one < 0.42,
        "primeiro aviso fecha os braços e abaixa a coroa")
    model.set_pose(DT, &"ring")
    _check(model._guards[0].rotation.y > before + 0.35 and model._guards[0].rotation.y < before + 0.64,
        "coroa começa pelo avanço do braço sem snap")
    for i in 20:
        model.set_pose(DT, &"ring", float(i) * 0.025)
        hull = hull.merge(_bounds(model))
    _check(model._guards[0].rotation.y > 0.36, "coroa aberta libera o espaço diante do peito")
    for i in 27:
        model.set_pose(DT, &"exposed", 0.25)
        if i % 6 == 0:
            hull = hull.merge(_bounds(model))
    _check(model._guards[0].rotation.y > 0.39 and model._crown.rotation.x > 0.22 and model._heart.scale.x > 1.07,
        "recuperação destaca sigilos e deixa manto aberto")
    model.set_ritual_stage(true)
    for i in 66:
        model.set_pose(DT, &"windup", float(i) / 65.0)
        if i % 6 == 0:
            hull = hull.merge(_bounds(model))
    _check(model._torso.position.y < stage_one - 0.115 and model._torso.rotation.y < -0.081
        and model._crown.rotation.y > 0.065, "segunda etapa tem guarda inclinada e mais baixa")
    actor.damaged.emit(9.0)
    var tilt_before: float = model._torso.rotation.x
    model.set_pose(DT, &"windup", 0.96)
    var hit_changed: bool = model._torso.rotation.x < tilt_before - 0.035
    for i in 23:
        model.set_pose(DT, &"exposed", 0.36)
        hull = hull.merge(_bounds(model))
    _check(hit_changed and model._hit < 0.01, "dano provoca recuo finito")
    print("Envelope ativo Odran: ", hull)
    _check(hull.position.y >= -0.001 and hull.end.y <= 2.6 and hull.position.x >= -1.2
        and hull.end.x <= 1.2 and hull.position.z >= -0.95 and hull.end.z <= 0.90,
        "pose ativa não invade o chão ou o envelope do rei")
    model.set_pose(0.0, &"idle")
    _check(model._hit == 0.0 and model._torso.position.y < Visual.HOME.y and model._torso.rotation.y < -0.095,
        "suspensão limpa a fase sem perder o estágio")
    model.fall_finished.connect(func(): fall_finishes += 1)
    var frozen: Transform3D = model._torso.transform
    model.set_pose(0.0, &"dead")
    paused = true
    await create_timer(0.14, true).timeout
    _check(model._torso.transform == frozen and fall_finishes == 0, "queda respeita pausa")
    paused = false
    for i in 54:
        await physics_frame
    _check(model._torso.scale.y <= 0.721 and _bounds(model).position.y >= -0.001 and fall_finishes == 1,
        "queda assenta e sinaliza fim uma única vez")
    frozen = model._torso.transform
    model.set_pose(0.0, &"dead")
    for i in 6:
        await physics_frame
    _check(get_processed_tweens().is_empty() and model._torso.transform == frozen and fall_finishes == 1,
        "modelo morto imóvel sem processamentos residuais")


func _sector(w: MeshInstance3D, p: Vector3, axis: Vector3, radius_in: float, radius_out: float, gap: float) -> bool:
    # Parâmetros reais e vértices reconstruídos pelo contrato do shader.
    # Mede também centróides dos triângulos para excluir um fechamento acidental da lacuna.
    var m: ShaderMaterial = w.material_override
    var inner: float = m.get_shader_parameter("radius_in")
    var outer: float = m.get_shader_parameter("radius_out")
    var angle: float = m.get_shader_parameter("gap_half_angle")
    var arrays := w.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var coords := PackedVector2Array()
    var side := Vector3(axis.z, 0.0, -axis.x)
    var close_angle := PI
    var maximum := 0.0
    var minimum := INF
    for i in vertices.size():
        var theta := angle + uv[i].x * (TAU - 2.0 * angle)
        var radius := lerpf(inner, outer, uv[i].y)
        var v := Vector3(sin(theta) * radius, vertices[i].y, cos(theta) * radius)
        var floor_delta := w.global_transform * v - p
        if floor_delta.y < 0.02 or floor_delta.y > 0.15:
            return false
        var q := Vector2(floor_delta.dot(side), floor_delta.dot(axis))
        var relative_angle := absf(atan2(q.x, q.y))
        maximum = maxf(maximum, q.length())
        minimum = minf(minimum, q.length())
        close_angle = minf(close_angle, relative_angle)
        if relative_angle < gap - 0.0002 or q.length() > radius_out + 0.0002 or q.length() < radius_in - 0.0002:
            return false
        coords.append(q)
    for j in range(0, order.size(), 3):
        var q := (coords[order[j]] + coords[order[j + 1]] + coords[order[j + 2]]) / 3.0
        if absf(atan2(q.x, q.y)) < gap - 0.0002:
            return false
    return absf(close_angle - gap) < 0.0002 and absf(maximum - radius_out) < 0.0002 \
        and (radius_in == 0.0 or absf(minimum - radius_in) < 0.0002)


func _effects(actor: Actor) -> void:
    var w := Visual.CrownVisual.new()
    actor.add_child(w)
    var twin := Visual.CrownVisual.new()
    root.add_child(twin)
    var p := Vector3(-188.5, 25.0, 63.8)
    var gap := 0.68
    var reach := 3.10
    _check(not w.visible and not w.is_processing() and not w.is_physics_processing(), "efeito nasce oculto e sem relógio")
    w.set_warning(p, Vector3.LEFT, reach, gap, 1.3)
    twin.set_warning(p, Vector3.LEFT, reach, gap)
    var warning: ArrayMesh = w.mesh
    var warning_verts: PackedInt32Array = warning.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
    _check(w.mesh == twin.mesh and _sector(w, p, Vector3.LEFT, 0.0, reach, gap),
        "aviso mantém a abertura e o alcance: %d tris" % (warning_verts.size() / 3))
    var moving: ArrayMesh
    var valid := true
    for axis: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
        for i in 8:
            if i == 4:
                gap = 0.54
            var inner := 0.08 + i * 0.35
            var outer := inner + 0.54
            w.set_ring(p, axis, inner, outer, gap, float(i) / 7.0)
            if moving == null:
                moving = w.mesh
            valid = valid and moving == w.mesh and _sector(w, p, axis, inner, outer, gap)
    var ring_indices: PackedInt32Array = moving.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
    _check(valid and moving != warning and moving.get_surface_count() == 1 and ring_indices.size() / 3 < 400,
        "32 coroas avançam mantendo a abertura em 4 eixos: %d tris" % (ring_indices.size() / 3))
    var local_material: bool = w.material_override != twin.material_override and w.material_override.shader == twin.material_override.shader
    w.clear()
    var cleared := not w.visible
    w.set_warning(p, Vector3.RIGHT, reach, gap)
    _check(local_material and cleared and w.visible and w.mesh == warning and is_equal_approx(w.custom_aabb.size.x, 6.2),
        "limpa/reabre, AABB cobre shader, materiais locais e malhas reutilizadas")
    twin.free()


func _palace() -> void:
    var p := Visual.PalaceVisual.new()
    var twin := Visual.PalaceVisual.new()
    root.add_child(p)
    root.add_child(twin)
    var hull: AABB = p.mesh.get_aabb()
    var mat: StandardMaterial3D = p.mesh.surface_get_material(0)
    var arrays := p.mesh.surface_get_arrays(0)
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var walkway := true
    var shaft := false
    for i in range(0, order.size(), 3):
        var a := vertices[order[i]]
        var b := vertices[order[i + 1]]
        var c := vertices[order[i + 2]]
        for x in [-0.65, -0.33, 0.0, 0.33, 0.65]:
            for y in [0.10, 0.50, 0.90, 1.30, 1.72]:
                walkway = walkway and Geometry3D.ray_intersects_triangle(Vector3(x, y, -1.0), Vector3.BACK, a, b, c) == null
        shaft = shaft or Geometry3D.ray_intersects_triangle(Vector3(-0.99, 0.90, -1.0), Vector3.BACK, a, b, c) is Vector3
    _check(p.mesh == twin.mesh and p.mesh.get_surface_count() == 1 and not mat.emission_enabled
        and not p.is_processing() and not p.is_physics_processing()
        and p.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and hull.end.y <= 2.40
        and hull.size.x <= 2.50 and hull.position.y >= 0.0 and shaft and walkway,
        "pórtico compartilhado e estático %.2f×%.2f, duas colunas com passagem realmente livre" % [hull.size.x, hull.size.y])
    twin.free()
    p.free()


func _run() -> void:
    var actor := Actor.new()
    actor.position = Vector3(-33.2, 8.0, 38.5)
    actor.rotation.y = 0.63
    root.add_child(actor)
    var model := Visual.new()
    var twin := Visual.new()
    actor.add_child(model)
    root.add_child(twin)
    _asset(model, twin)
    _effects(actor)
    _palace()
    await _test_pose(model, actor)
    actor.free()
    twin.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
