extends SceneTree
## Verifica a malha, as poses e a pausa no Godot. Não captura render em janela.
const Visual = preload("res://scripts/entities/dona_brota_visual.gd")
const DT := 1.0 / 60.0
var pass_count := 0
var failures := 0


class Encounter extends Node3D:
    signal damaged(amount: float)


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    pass_count += int(ok)
    failures += int(not ok)


func _envelope(model: Node3D) -> AABB:
    var inverse := model.global_transform.affine_inverse()
    var seeded := false
    var box := AABB()
    for mesh: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        var trans := inverse * mesh.global_transform
        var vertices: PackedVector3Array = mesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        for v in vertices:
            var p := trans * v
            box = box.expand(p) if seeded else AABB(p, Vector3.ZERO)
            seeded = true
    return box


func _run() -> void:
    var encounter := Encounter.new()
    root.add_child(encounter)
    var model := Visual.new()
    var twin := Visual.new()
    encounter.add_child(model)
    root.add_child(twin)

    var a := model.find_children("*", "MeshInstance3D", true, false)
    var b := twin.find_children("*", "MeshInstance3D", true, false)
    var resources := {}
    var shared := a.size() == 11 and b.size() == a.size()
    var material: Material
    var triangles := 0
    for i in mini(a.size(), b.size()):
        var mesh: ArrayMesh = a[i].mesh
        shared = shared and mesh == b[i].mesh and mesh.get_surface_count() == 1
        resources[mesh] = true
        var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
        triangles += indices.size() / 3
        if material == null:
            material = mesh.surface_get_material(0)
        shared = shared and mesh.surface_get_material(0) == material and not indices.is_empty()
    _check(shared and resources.size() == 6 and triangles <= 900,
        "seis malhas e um material compartilhados, %d triângulos por guardiã" % triangles)
    _check(not model.is_physics_processing() and not model.is_processing()
        and model.find_children("*", "CollisionObject3D", true, false).is_empty()
        and model.find_children("*", "Light3D", true, false).is_empty(),
        "modelo sem polling, física ou luz dinâmica")

    var hull := _envelope(model)
    var tremor_seen := false
    for i in 67:
        model.set_pose(DT, &"windup", float(i) / 66.0)
        if i % 6 == 0:
            hull = hull.merge(_envelope(model))
        tremor_seen = tremor_seen or absf(model._crown.rotation.z) > 0.014
    _check(model._petals[0].rotation.x < -0.34 and model._roots[0].rotation.x > 0.32
        and model._stem.scale.y < 0.86 and tremor_seen, "aviso reúne raízes, fecha pétalas e treme")
    var before: Transform3D = model._stem.transform
    var petal_before: float = model._petals[0].rotation.x
    model.set_pose(DT, &"eruption", 0.0)
    _check(model._stem.position == before.origin and absf(model._petals[0].rotation.x - petal_before) < 0.43,
        "impacto nasce da pose anterior sem corte")
    var peak := 0.0
    for i in range(1, 17):
        model.set_pose(DT, &"eruption", float(i) / 16.0)
        peak = maxf(peak, model._petals[0].rotation.x)
        hull = hull.merge(_envelope(model))
    _check(peak > 0.39, "erupção abre o sino rapidamente")

    for i in 38:
        model.set_pose(DT, &"exposed", float(i) / 148.0)
    hull = hull.merge(_envelope(model))
    _check(model._petals[0].rotation.x > 0.53 and model._stem.scale.y < 0.83,
        "coração exposto com folhas e haste baixas, distinto do aviso")
    encounter.damaged.emit(5.0)
    var kick: float = model._hit
    for i in 17:
        model.set_pose(DT, &"exposed", 0.42)
    _check(kick > 0.68 and model._hit < 0.01, "sinal de dano causa reação finita sem mudar o combate")
    _check(hull.position.y >= -0.001 and hull.end.y <= 2.45 and hull.position.x >= -0.93 and hull.end.x <= 0.93
        and hull.position.z >= -0.93 and hull.end.z <= 0.93, "silhueta ativa respeita o chão e o envelope do acerto")
    print("Envelope ativo local: ", hull)

    for i in 18:
        model.set_pose(DT, &"windup", 0.91)
    encounter.damaged.emit(4.0)
    var gathering := model._petals[0].rotation.x < -0.34 and model._hit > 0.0
    model.set_pose(0.0, &"idle", 0.0)
    _check(gathering and model._hit == 0.0 and model._stem.rotation.is_zero_approx()
        and model._stem.scale.is_equal_approx(Vector3.ONE) and is_equal_approx(model._petals[0].rotation.x, 0.10)
        and is_equal_approx(model._roots[0].rotation.x, 0.0) and get_processed_tweens().is_empty(),
        "suspensão reassenta o preparo sem fase ou Tween residual")
    for i in 24:
        model.set_pose(DT, &"exposed", float(i) / 148.0)
    before = model._stem.transform
    model.set_pose(0.0, &"dead")
    _check(model._wilting and model._stem.transform == before, "murcha inicia na pose em curso")
    paused = true
    await create_timer(0.18, true).timeout
    _check(model._stem.transform == before and not model._wilt_finished, "murcha congela durante a pausa")
    paused = false
    for i in 49:
        await physics_frame
    _check(model._wilt_finished and model._stem.scale.y < 0.68 and _envelope(model).position.y >= -0.001,
        "murcha conclui sem afundar o modelo")
    before = model._stem.transform
    model.set_pose(DT, &"dead")
    for i in 10:
        await physics_frame
    _check(model._stem.transform == before and get_processed_tweens().is_empty(),
        "pose final permanece imóvel e não reinicia o Tween")

    encounter.free()
    twin.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    print("Dona Brota visual: %d passaram, %d falharam" % [pass_count, failures])
    quit(int(failures != 0))
