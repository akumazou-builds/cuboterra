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


func _wave_test(actor: Actor) -> void:
    var cue := Visual.WaveVisual.new()
    actor.add_child(cue)
    var twin := Visual.WaveVisual.new()
    root.add_child(twin)
    var valid := not cue.visible
    var at := Vector3(-230.5, 16.875, -48.5)
    var near_clip := true
    for axis: Vector3 in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
        cue.set_warning(at, axis, 6.8, 1.25, 1.1)
        twin.set_warning(at, axis, 5.5, 0.88)
        valid = valid and cue.visible and cue.mesh == twin.mesh and _extent_test(cue, at, axis, 1.25, 0.0, 6.8)
        var warning: ArrayMesh = cue.mesh
        for i in 5:
            var progress := float(i) * 0.25
            var center := at + axis * (progress * 6.8)
            cue.set_crest(center, axis, 1.25, 0.30, progress)
            twin.set_crest(center, axis, 0.88, 0.34, progress)
            near_clip = near_clip and cue.visible and cue.mesh == twin.mesh and cue.mesh != warning
            near_clip = near_clip and _extent_test(cue, center, axis, 1.25, -0.30, 0.30)
    _check(valid, "aviso compartilha malha e mantém centro, eixos e tamanho do sinal com pai rodado")
    _check(near_clip, "crista acompanha largura, profundidade e centro nos quatro eixos cardinais")
    var material: StandardMaterial3D = cue.mesh.surface_get_material(0)
    cue.clear()
    var cleared := not cue.visible
    cue.set_warning(at, Vector3.BACK, 6.8, 1.25)
    var shown := cue.visible
    cue.set_crest(at, Vector3.ZERO, 1.25, 0.30, 0.0)
    _check(cleared and shown and not cue.visible and not cue.is_processing() and not cue.is_physics_processing()
        and material.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED
        and not material.no_depth_test and material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
        "faixa reabre após limpar, rejeita vetor inválido e respeita a profundidade da cena")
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
    _wave_test(actor)
    await _model_test(vis, copy, actor)
    copy.free()
    actor.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
