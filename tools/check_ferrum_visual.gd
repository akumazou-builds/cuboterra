extends SceneTree
## Pose e geometria real das três placas no Godot; não abre janela ou mundo.
const Visual = preload("res://scripts/entities/ferrum_visual.gd")
const DT := 1.0 / 60.0
var failures := 0
var finish := 0


class Actor extends Node3D:
    signal damaged(amount: float)
    signal impact_at(index: int, point: Vector3, radius: float)


func _initialize() -> void:
    _run.call_deferred()


func _assert(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _bounds(vis: Node3D) -> AABB:
    var result := AABB()
    var fresh := true
    var inverse := vis.global_transform.affine_inverse()
    for m: MeshInstance3D in vis.find_children("*", "MeshInstance3D", true, false):
        var at := inverse * m.global_transform
        var vertices: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        for v in vertices:
            var p := at * v
            result = AABB(p, Vector3.ZERO) if fresh else result.expand(p)
            fresh = false
    return result


func _asset_check(view: Node3D, twin: Node3D) -> void:
    var a := view.find_children("*", "MeshInstance3D", true, false)
    var b := twin.find_children("*", "MeshInstance3D", true, false)
    var unique := {}
    var tri := 0
    var mat: StandardMaterial3D
    var shared := a.size() == 8 and b.size() == a.size()
    for i in mini(a.size(), b.size()):
        var instance: MeshInstance3D = a[i]
        var m: ArrayMesh = instance.mesh
        unique[m] = true
        var order: PackedInt32Array = m.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
        tri += order.size() / 3
        if mat == null:
            mat = m.surface_get_material(0)
        shared = shared and m == b[i].mesh and m.get_surface_count() == 1 and mat == m.surface_get_material(0)
        shared = shared and instance.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _assert(shared and unique.size() == 6 and tri <= 700 and not mat.emission_enabled
        and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
        "oito partes, seis malhas e um material compartilhado; %d tris" % tri)
    _assert(not view.is_physics_processing() and not view.is_processing()
        and view.find_children("*", "Light3D", true, false).is_empty()
        and view.find_children("*", "CollisionObject3D", true, false).is_empty(), "modelo sem monitor, luz ou física")


func _pose_check(view: Node3D, actor: Actor) -> void:
    var envelope := _bounds(view)
    for i in 68:
        view.set_pose(DT, &"windup", float(i) / 67.0)
        if i % 6 == 0:
            envelope = envelope.merge(_bounds(view))
    _assert(view._body.position.y < 0.36 and view._arms[0].rotation.x > 0.42
        and absf(view._shields[0].rotation.y) < 0.041, "aviso agacha, ergue manoplas e fecha a proteção")
    var before: float = view._arms[0].rotation.x
    actor.impact_at.emit(0, Vector3.ZERO, 1.15)
    view.set_pose(DT, &"pulse", 0.0)
    _assert(before - view._arms[0].rotation.x < 0.60 and view._arms[0].rotation.x < before - 0.23,
        "golpe inicia na pose anterior, sem salto instantâneo")
    var distinct := true
    for i in 3:
        actor.impact_at.emit(i, Vector3.ZERO, 1.15)
        for j in 8:
            view.set_pose(DT, &"pulse", j * 0.021)
            envelope = envelope.merge(_bounds(view))
        var l: float = view._arms[0].rotation.x
        var r: float = view._arms[1].rotation.x
        if i == 0:
            distinct = distinct and l < -0.70 and r > 0.17
        elif i == 1:
            distinct = distinct and r < -0.70 and l > 0.17
        else:
            distinct = distinct and l < -0.70 and r < -0.70
    _assert(distinct, "os três impactos usam esquerda, direita e as duas manoplas")
    for i in 25:
        view.set_pose(DT, &"exposed", 0.21)
        if i % 4 == 0:
            envelope = envelope.merge(_bounds(view))
    _assert(view._shields[0].rotation.y > 1.00 and view._shields[1].rotation.y < -1.00
        and view._crown.rotation.x > 0.23, "recuperação mantém núcleo desprotegido e elmo baixo")
    actor.damaged.emit(8.0)
    var tilt: float = view._body.rotation.x
    view.set_pose(DT, &"exposed", 0.34)
    var kick: bool = view._body.rotation.x < tilt - 0.045
    for i in 24:
        view.set_pose(DT, &"exposed", 0.34)
        envelope = envelope.merge(_bounds(view))
    _assert(kick and view._recoil < 0.01, "dano recua sem manter animação de golpe")
    print("Ferrúm: envelope ativo local ", envelope)
    _assert(envelope.position.y >= -0.001 and envelope.end.y <= 2.24 and envelope.position.x >= -1.26
        and envelope.end.x <= 1.26 and envelope.position.z >= -1.33 and envelope.end.z <= 0.72,
        "silhueta ativa respeita o chão e o envelope previsto")
    for i in 19:
        view.set_pose(DT, &"windup", 0.82)
    actor.damaged.emit(3.0)
    view.set_pose(0.0, &"idle")
    _assert(view._body.position.is_equal_approx(Visual.BODY_HOME) and view._body.rotation.is_zero_approx()
        and view._recoil == 0.0 and is_equal_approx(view._shields[0].rotation.y, 0.32),
        "ao suspender neutraliza a pose sem manter aviso ou dano")
    view.fall_finished.connect(func(): finish += 1)
    var transform_before: Transform3D = view._body.transform
    view.set_pose(0.0, &"dead")
    paused = true
    await create_timer(0.14, true).timeout
    _assert(view._body.transform == transform_before and finish == 0, "queda congela enquanto jogo está pausado")
    paused = false
    for i in 49:
        await physics_frame
    _assert(view._body.scale.y < 0.74 and _bounds(view).position.y >= -0.001 and finish == 1,
        "queda assenta acima do piso e avisa o controlador")
    transform_before = view._body.transform
    view.set_pose(0.0, &"dead")
    for i in 6:
        await physics_frame
    _assert(view._body.transform == transform_before and finish == 1 and get_processed_tweens().is_empty(),
        "derrota final sem Tween pendente ou sinal repetido")


func _pattern_check(actor: Actor) -> void:
    var cue := Visual.PatternVisual.new()
    actor.add_child(cue)
    var twin := Visual.PatternVisual.new()
    root.add_child(twin)
    var centers := PackedVector3Array([Vector3(-180.5, 31, 43.5), Vector3(-183.5, 31, 43.5), Vector3(-183.5, 30, 46.5)])
    var radius := 1.15
    _assert(not cue.visible and not cue.is_physics_processing() and not cue.is_processing(),
        "placas começam ocultas e não criam relógio")
    cue.set_pattern(centers, radius, 1.10, 0.56)
    twin.set_pattern(centers, radius)
    var initial: ArrayMesh = cue.mesh
    var arrays := initial.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var tags: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var radial: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV2]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var indicators := [0, 0, 0]
    var ticks := [0, 0, 0]
    var arms_right := [false, false, false]
    var arms_left := [false, false, false]
    var longest := [0.0, 0.0, 0.0]
    var radii := true
    var pip_count := [0, 0, 0]
    for i in vertices.size():
        var id := int(tags[i].x)
        var mode := int(tags[i].y)
        var p := cue.global_transform * vertices[i] - centers[id]
        var dist := Vector2(p.x, p.z).length()
        radii = radii and dist <= radius + 0.0001 and p.y > 0.02 and p.y < 0.055
        radii = radii and radial[i].distance_to(Vector2(p.x, p.z) / radius) < 0.0001
        longest[id] = maxf(longest[id], dist)
        if mode == 2:
            indicators[id] += 1
            if p.z > radius * 0.63:
                pip_count[id] += 1
        if mode == 3:
            ticks[id] += 1
    _assert(cue.visible and initial.get_surface_count() == 1 and order.size() / 3 <= 490
        and cue.global_basis.is_equal_approx(Basis.IDENTITY), "um lote indexado mundial, %d tris para as três placas" % (order.size() / 3))
    _assert(radii and radial.size() == vertices.size() and is_equal_approx(longest[0], radius) and absf(longest[1] - radius) < 0.0001
        and absf(longest[2] - radius) < 0.0001, "raio, piso e coordenadas radiais correspondem aos vértices reais de cada placa")
    for q in range(0, order.size(), 3):
        var id := int(tags[order[q]].x)
        if int(tags[order[q]].y) != 2:
            continue
        var relative := PackedVector2Array()
        for j in 3:
            var v := cue.global_transform * vertices[order[q + j]] - centers[id]
            relative.append(Vector2(v.x, v.z))
        for side in [-1, 1]:
            var sample := Vector2(side * 0.201, 0.120) * radius
            if Geometry2D.point_is_inside_triangle(sample, relative[0], relative[1], relative[2]):
                if side < 0:
                    arms_left[id] = true
                else:
                    arms_right[id] = true
    _assert(indicators[0] > 0 and arms_left[1] and not arms_left[2] and not arms_right[1] and arms_right[2]
        and pip_count == [4, 8, 12] and ticks == [24, 24, 24],
        "três glifos mais a contagem 1/2/3 independem da cor; batida acrescenta dentes")
    var cue_material: ShaderMaterial = cue.material_override
    var ground: Color = cue_material.get_shader_parameter("ground_ink")
    var border: Color = cue_material.get_shader_parameter("border_ink")
    var number: Color = cue_material.get_shader_parameter("digit_ink")
    var alternate := ground.srgb_to_linear() * 0.77
    alternate = alternate.lerp(border.srgb_to_linear(), 0.22)
    var contrast := (number.srgb_to_linear().get_luminance() + 0.05) / (alternate.get_luminance() + 0.05)
    var program := cue_material.shader.code
    _assert(contrast > 4.5 and "inner_rim" in program and "hatch" in program and not "TIME" in program and not "EMISSION" in program,
        "contraste do número na hachura %.2f:1; borda, contorno duplo e hachura declarados sem TIME" % contrast)
    _assert(cue.next_index == 0 and cue._current == -1 and cue._spent == 0 and cue.impact_fade == 0.0
        and cue._animation == null and cue_material.get_shader_parameter("next_index") == 0,
        "aviso inicia com as três placas prontas e o contorno da primeira, sem relógio")
    for i in 13:
        await physics_frame
    _assert(cue.next_index == 0 and cue._animation == null and get_processed_tweens().is_empty(),
        "tempo sozinho não muda a placa prevista")

    cue.impact(0, centers[2], radius)
    cue.impact(0, centers[0], radius * 0.79)
    _assert(cue.next_index == 0 and cue._current == -1 and cue._animation == null,
        "rejeita centro/raio errado antes de animar")
    cue.impact(0, centers[0], radius)
    var first: Tween = cue._animation
    _assert(cue._current == 0 and cue.next_index == 1 and cue._spent == 1 and cue.impact_fade == 1.0
        and cue_material.get_shader_parameter("impact_index") == 0 and cue_material.get_shader_parameter("next_index") == 1
        and cue_material.get_shader_parameter("spent_mask") == 1 and first != null,
        "primeira batida destaca dentes, gasta primeira e move contorno para segunda")
    for i in 4:
        await physics_frame
    var fade: float = cue.impact_fade
    cue.impact(0, centers[0], radius)
    cue.set_pattern(centers, radius)
    _assert(cue._animation == first and cue.impact_fade == fade and fade < 1.0 and fade > 0.0
        and cue._current == 0 and cue.next_index == 1 and cue._spent == 1,
        "repetição de aviso ou impacto não renova o Tween nem move a ordem")
    paused = true
    await create_timer(0.09, true).timeout
    var frozen: bool = cue.impact_fade == fade and cue.next_index == 1
    paused = false
    for i in 13:
        await physics_frame
    _assert(frozen and cue.impact_fade == 0.0 and cue._animation == null and cue.next_index == 1
        and cue.mesh == initial and cue_material.get_shader_parameter("impact_index") == 0 and get_processed_tweens().is_empty(),
        "pausa congela só o impacto; fade finito sem alterar ordem, piso, malha ou placa gasta")

    cue.impact(1, centers[1], radius)
    _assert(cue._current == 1 and cue.next_index == 2 and cue._spent == 3 and cue.mesh == initial
        and cue.material_override != twin.material_override and cue_material.shader == twin.material_override.shader
        and twin._current == -1 and twin.next_index == 0,
        "segunda batida usa a mesma geometria e só estado local")
    cue.impact(2, centers[2], radius)
    _assert(cue._current == 2 and cue.next_index == -1 and cue._spent == 7 and cue.impact_fade == 1.0
        and cue_material.get_shader_parameter("next_index") == -1, "última batida não antecipa nem anuncia quarta placa")
    paused = true
    cue.clear()
    var cleared: bool = not cue.visible and cue._current == -1 and cue.next_index == -1 and cue._spent == 0
    await create_timer(0.05, true).timeout
    paused = false
    for i in 3:
        await physics_frame
    cue.set_pattern(centers, radius)
    _assert(cleared and cue.visible and cue.mesh == initial and cue.next_index == 0 and cue.impact_fade == 0.0
        and get_processed_tweens().is_empty(), "limpa até em pausa e reapresenta o mesmo lote sem resíduos")
    cue.impact(0, centers[0], radius)
    cue.impact(2, centers[2], radius)
    cue.impact(1, centers[1], radius)
    _assert(cue._current == 2 and cue.next_index == -1 and cue._spent == 5,
        "um pulso ausente não pinta a placa pulada; sinal atrasado é ignorado")
    cue.set_pattern(PackedVector3Array([centers[0]]), radius)
    for i in 3:
        await physics_frame
    _assert(not cue.visible and cue.next_index == -1 and cue._animation == null and get_processed_tweens().is_empty(),
        "marcas incompletas não são apresentadas e limpam o fade")
    cue.visibility_changed.connect(func():
        if cue.visible:
            cue.clear())
    cue.set_pattern(centers, radius)
    cue.impact(0, centers[0], radius)
    _assert(not cue.visible and cue.next_index == -1 and cue._animation == null,
        "cancelar no show síncrono não deixa próxima placa ou Tween")
    twin.free()


func _run() -> void:
    var actor := Actor.new()
    actor.position = Vector3(-43.0, 4.0, 83.0)
    actor.rotation.y = 0.63
    root.add_child(actor)
    var model := Visual.new()
    var twin := Visual.new()
    actor.add_child(model)
    root.add_child(twin)
    _asset_check(model, twin)
    await _pattern_check(actor)
    await _pose_check(model, actor)
    actor.free()
    twin.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
