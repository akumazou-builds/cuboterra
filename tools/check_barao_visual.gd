extends SceneTree
## Exercita o modelo, sua queda e as dimensões reais da crista sem abrir janela.
const Visual = preload("res://scripts/entities/barao_visual.gd")
const DT := 1.0 / 60.0
var failures := 0
var finish := 0


class Actor extends Node3D:
    signal damaged(amount: float)


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _points(part: MeshInstance3D) -> PackedVector3Array:
    return part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


func _bounds(vis: Node3D) -> AABB:
    var result := AABB()
    var seen := false
    var inverse := vis.global_transform.affine_inverse()
    for m: MeshInstance3D in vis.find_children("*", "MeshInstance3D", true, false):
        var at := inverse * m.global_transform
        for v in _points(m):
            var p := at * v
            result = result.expand(p) if seen else AABB(p, Vector3.ZERO)
            seen = true
    return result


func _model_test(vis: Node3D, copy: Node3D, actor: Actor) -> void:
    var a := vis.find_children("*", "MeshInstance3D", true, false)
    var b := copy.find_children("*", "MeshInstance3D", true, false)
    var triangles := 0
    var mat: StandardMaterial3D
    var unique := {}
    var shared := a.size() == 6 and b.size() == a.size()
    for i in mini(a.size(), b.size()):
        var part: MeshInstance3D = a[i]
        var m: ArrayMesh = part.mesh
        var indices: PackedInt32Array = m.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
        triangles += indices.size() / 3
        unique[m] = true
        if mat == null:
            mat = m.surface_get_material(0)
        shared = shared and m == b[i].mesh and m.get_surface_count() == 1 and mat == m.surface_get_material(0)
        shared = shared and part.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _check(shared and unique.size() == 5 and triangles <= 650 and not mat.emission_enabled
        and mat.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
        "seis partes, cinco malhas e um material opaco compartilhado; %d tris" % triangles)
    _check(not vis.is_processing() and not vis.is_physics_processing()
        and vis.find_children("*", "Light3D", true, false).is_empty()
        and vis.find_children("*", "CollisionObject3D", true, false).is_empty(), "modelo sem loop ou nós físicos/luz")

    var hull := _bounds(vis)
    var frame_before: Vector3 = vis._torso.position
    for i in 72:
        vis.set_pose(DT, &"windup", float(i) / 71.0)
        if i % 6 == 0:
            hull = hull.merge(_bounds(vis))
    _check(absf(vis._gates[0].rotation.y) < 0.055 and absf(vis._gates[1].rotation.y) < 0.055
        and vis._torso.position.y < frame_before.y - 0.10 and vis._valve.rotation.z > 0.57,
        "aviso abaixa o chassi, tranca as duas folhas e gira o volante")
    var shut: float = vis._gates[0].rotation.y
    vis.set_pose(DT, &"wave")
    _check(vis._gates[0].rotation.y > 0.31 and vis._gates[0].rotation.y - shut < 0.57,
        "onda abre a comporta com resposta no primeiro quadro, sem corte")
    for i in 24:
        vis.set_pose(DT, &"wave", float(i) / 23.0)
        hull = hull.merge(_bounds(vis))
    _check(vis._gates[0].rotation.y > 1.04 and vis._gates[1].rotation.y < -1.04,
        "duas folhas abrem em sentidos contrários expondo o volante")
    for i in 30:
        vis.set_pose(DT, &"exposed", 0.15)
        if i % 6 == 0:
            hull = hull.merge(_bounds(vis))
    _check(vis._gates[0].rotation.y > 1.12 and vis._crown.rotation.x > 0.19,
        "janela exposta mantém as placas abertas e a cabeça caída")
    actor.damaged.emit(7.0)
    var lean: float = vis._torso.rotation.x
    vis.set_pose(DT, &"exposed", 0.31)
    var recoiled: bool = vis._torso.rotation.x < lean - 0.045
    for i in 19:
        vis.set_pose(DT, &"exposed", 0.31)
        hull = hull.merge(_bounds(vis))
    _check(recoiled and vis._kick < 0.01, "sinal de dano produz recuo finito")
    print("Envelope ativo, em coordenadas locais: ", hull)
    _check(hull.position.y >= -0.001 and hull.end.y <= 2.24 and hull.position.x >= -1.20
        and hull.end.x <= 1.20 and hull.position.z >= -1.20 and hull.end.z <= 0.65,
        "silhueta medida apoia-se acima do piso e permanece dentro da faixa do modelo")
    for i in 20:
        vis.set_pose(DT, &"windup", 0.95)
    actor.damaged.emit(2.0)
    vis.set_pose(0.0, &"idle")
    _check(vis._torso.position.is_equal_approx(Visual.TORSO_HOME) and vis._torso.rotation.is_zero_approx()
        and is_equal_approx(vis._gates[0].rotation.y, Visual.OPEN) and vis._kick == 0.0,
        "suspender devolve pose neutra sem deixar aviso intermediário")
    vis.fall_finished.connect(func(): finish += 1)
    vis.set_pose(0.0, &"dead")
    var before: Transform3D = vis._torso.transform
    paused = true
    await create_timer(0.13, true).timeout
    _check(vis._torso.transform == before and finish == 0, "queda congela quando o jogo pausa")
    paused = false
    for i in 49:
        await physics_frame
    _check(vis._torso.position.y < 0.36 and _bounds(vis).position.y >= -0.001 and finish == 1,
        "queda finita assenta sem cruzar o piso e informa o controlador")
    before = vis._torso.transform
    vis.set_pose(0.0, &"dead")
    for i in 6:
        await physics_frame
    _check(get_processed_tweens().is_empty() and finish == 1 and vis._torso.transform == before,
        "derrota final imóvel, sem repetir nem deixar Tween ativo")


func _extent_test(wave: MeshInstance3D, at: Vector3, axis: Vector3, half_width: float, start: float, end: float) -> bool:
    var side := Vector3(axis.z, 0, -axis.x)
    var minima := Vector2(INF, INF)
    var maxima := Vector2(-INF, -INF)
    for p in _points(wave):
        var delta := wave.global_transform * p - at
        var foot := Vector2(side.dot(delta), axis.dot(delta))
        minima = minima.min(foot)
        maxima = maxima.max(foot)
        if delta.y < 0.02 or delta.y > 0.14:
            return false
    return minima.distance_to(Vector2(-half_width, start)) < 0.0002 and maxima.distance_to(Vector2(half_width, end)) < 0.0002


func _validate_preview(cue: MeshInstance3D) -> void:
    # Reconstrói em CPU os vértices que o shader desloca; não mede pixels.
    var arrays := cue.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var ink: ShaderMaterial = cue.material_override
    var advance: float = ink.get_shader_parameter("arrow_shift")
    var area := 0.0
    var tips := {}
    var safe := order.size() == 72 and advance > 0.0
    for i in range(0, order.size(), 3):
        var tri: Array[Vector2] = []
        var directed := uv[order[i]].x > 0.5
        for j in 3:
            var k: int = order[i + j]
            var v := Vector2(vertices[k].x, vertices[k].z)
            safe = safe and (uv[k].x > 0.5) == directed
            safe = safe and absf(v.x) <= 1.0 and v.y >= 0.0 and v.y <= 1.0 + 0.00001
            if directed:
                for t in [0.0, 0.125, 0.25, 0.5, 0.75, 1.0]:
                    safe = safe and absf(v.x) <= 0.47 + 0.00001 and v.y + advance * t < 0.977
                if absf(v.x) < 0.001:
                    tips[roundi(v.y * 1000.0)] = true
            tri.append(v)
        area += absf((tri[1] - tri[0]).cross(tri[2] - tri[0])) * 0.5
    # 4 pontas, cada uma com duas bordas da fita (z e z + .031).
    _check(safe and tips.size() == 8 and area / 2.0 < 0.28 and area / 2.0 > 0.24,
        "24 tris, 4 sinais avançam dentro dos trilhos e %.1f%% da água fica livre" % ((1.0 - area / 2.0) * 100.0))


func _wave_test(actor: Actor) -> void:
    var cue := Visual.WaveVisual.new()
    actor.add_child(cue)
    var twin := Visual.WaveVisual.new()
    root.add_child(twin)
    var valid := not cue.visible
    var at := Vector3(-230.5, 16.875, -48.5)
    var near_clip := true
    var shape_bound := true
    var mat: ShaderMaterial = cue.material_override
    var other: ShaderMaterial = twin.material_override
    _check(not cue.visible and not cue.is_processing() and not cue.is_physics_processing()
        and cue.get_child_count() == 0 and mat != other and mat.shader == other.shader,
        "um nó, um material por aviso e um shader compartilhado, sem relógio em idle")
    for axis: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
        cue.set_warning(at, axis, 6.8, 1.25, 1.16)
        twin.set_warning(at, axis, 5.5, 0.88)
        valid = valid and cue.visible and cue.mesh == twin.mesh and _extent_test(cue, at, axis, 1.25, 0.0, 6.8)
        valid = valid and mat.get_shader_parameter("travel") == 0.0 and mat.get_shader_parameter("crest") == false
        var warning: ArrayMesh = cue.mesh
        for i in 5:
            var progress := float(i) * 0.25
            var center := at + axis * (progress * 6.8)
            cue.set_crest(center, axis, 1.25, 0.30, progress)
            twin.set_crest(center, axis, 0.88, 0.34, progress)
            near_clip = near_clip and cue.visible and cue.mesh == twin.mesh and cue.mesh != warning
            near_clip = near_clip and _extent_test(cue, center, axis, 1.25, -0.30, 0.30)
            near_clip = near_clip and cue._animation == null and mat.get_shader_parameter("crest") == true \
                and mat.get_shader_parameter("travel") == progress
            var crest_indices: PackedInt32Array = cue.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
            shape_bound = shape_bound and crest_indices.size() == 18 and cue.mesh.get_aabb().size.y > 0.1 \
                and cue.mesh.get_aabb().size.y < 0.111
    _check(valid, "aviso compartilha malha e mantém centro, eixos e tamanho do sinal com pai rodado")
    _check(near_clip, "crista acompanha largura, profundidade e centro nos quatro eixos cardinais")
    _check(shape_bound, "crista facetada: seis tris, sobe apenas 0,11 bloco sobre o offset da água")
    var code: String = mat.shader.code
    var dark: Color = mat.get_shader_parameter("deep_ink")
    var light: Color = mat.get_shader_parameter("foam_ink")
    var d := dark.srgb_to_linear()
    var l := light.srgb_to_linear()
    var luma := Vector3(0.2126, 0.7152, 0.0722)
    var contrast := (Vector3(l.r, l.g, l.b).dot(luma) + 0.05) / (Vector3(d.r, d.g, d.b).dot(luma) + 0.05)
    _check(code.contains("render_mode unshaded") and not code.contains("ALPHA") and not code.contains("TIME")
        and not code.contains("depth_test_disabled") and not code.contains("EMISSION")
        and code.contains("VERTEX.z += UV.x * travel * arrow_shift")
        and code.contains("0.50 + 0.25 * tooth") and contrast >= 8.0,
        "contraste nominal %.2f:1, crista dentada e opaca respeitando profundidade" % contrast)
    cue.clear()
    var cleared := not cue.visible
    cue.set_warning(at, Vector3.BACK, 6.8, 1.25, 1.16)
    var shown := cue.visible
    _validate_preview(cue)
    var same_mesh := cue.mesh
    for i in 10:
        await physics_frame
    var clock: Tween = cue._animation
    var advancing: float = mat.get_shader_parameter("travel")
    cue.set_warning(at, Vector3.BACK * 2.0, 6.8, 1.25, 1.16)
    _check(cue._animation == clock and clock != null and advancing > 0.0 and advancing < 1.0
        and mat.get_shader_parameter("travel") == advancing and cue.mesh == same_mesh,
        "prévia de 1,16 s avança suavemente e anúncio duplicado não reinicia")
    paused = true
    await create_timer(0.14, true, true).timeout
    _check(mat.get_shader_parameter("travel") == advancing and cue._animation == clock,
        "pausa congela sinais internos sem deslocar trilhos")
    paused = false
    for i in 9:
        await physics_frame
    _check(mat.get_shader_parameter("travel") > advancing and cue.mesh == same_mesh,
        "retomar continua o mesmo avanço sem substituir a malha")
    cue.set_crest(at, Vector3.BACK, 1.25, 0.30, 0.22)
    _check(cue._animation == null and not clock.is_valid() and mat.get_shader_parameter("travel") == 0.22,
        "crista interrompe a animação de aviso e recebe exatamente o progresso físico")
    cue.set_crest(at, Vector3.ZERO, 1.25, 0.30, 0.0)
    _check(cleared and shown and not cue.visible and mat.get_shader_parameter("crest") == false
        and mat.get_shader_parameter("travel") == 0.0, "rejeita vetor inválido e limpa antes de esconder")
    cue.set_warning(at, Vector3.BACK, 6.8, 1.25, 0.08)
    for i in 9:
        await physics_frame
    cue.set_warning(at, Vector3.BACK, 6.8, 1.25, 0.08)
    _check(cue.visible and cue._animation == null and mat.get_shader_parameter("travel") == 1.0,
        "aviso completo mantém posição e fica sem relógio até o sinal de impacto")
    cue.clear()
    cue.visibility_changed.connect(func():
        if cue.visible:
            cue.clear())
    cue.set_warning(at, Vector3.BACK, 6.8, 1.25, 1.16)
    _check(not cue.visible and cue._animation == null and mat.get_shader_parameter("travel") == 0.0,
        "cancelamento síncrono na visibilidade mata a animação já criada")
    twin.set_warning(at, Vector3.BACK, 6.8, 1.25, 1.16)
    var exit_clock: Tween = twin._animation
    root.remove_child(twin)
    _check(not twin.visible and twin._animation == null and exit_clock != null and not exit_clock.is_valid()
        and not get_processed_tweens().any(func(tween: Tween) -> bool: return tween.is_valid()),
        "sair da árvore encerra a animação sem sobrar Tween válido")
    twin.free()


func _run() -> void:
    var actor := Actor.new()
    actor.position = Vector3(-19.0, 4.0, -105.0)
    actor.rotation.y = 0.61
    root.add_child(actor)
    var vis := Visual.new()
    var copy := Visual.new()
    actor.add_child(vis)
    root.add_child(copy)
    await _wave_test(actor)
    await _model_test(vis, copy, actor)
    copy.free()
    actor.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
