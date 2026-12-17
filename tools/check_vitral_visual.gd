extends SceneTree
## Inicializa os visuais reais, mede poses, geometria da cruz e pausa da queda.
## Não abre a janela do jogo, nem grava um mundo.
const Visual = preload("res://scripts/entities/vitral_visual.gd")
const Boss = preload("res://scripts/entities/vitral_boss.gd")
const DT := 1.0 / 60.0
var passes := 0
var failures := 0
var falls := 0


class Encounter extends Node3D:
    signal damaged(amount: float)


func _initialize() -> void:
    _run.call_deferred()


func _check(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    passes += int(ok)
    failures += int(not ok)


func _envelope(model: Node3D) -> AABB:
    var inverse := model.global_transform.affine_inverse()
    var seeded := false
    var bounds := AABB()
    for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        var pose := inverse * m.global_transform
        var points: PackedVector3Array = m.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        for point in points:
            var p := pose * point
            bounds = bounds.expand(p) if seeded else AABB(p, Vector3.ZERO)
            seeded = true
    return bounds


func _asset_test(model: Node3D, clone: Node3D) -> void:
    var a := model.find_children("*", "MeshInstance3D", true, false)
    var b := clone.find_children("*", "MeshInstance3D", true, false)
    var resources := {}
    var palette := {}
    var shared := a.size() == 6 and b.size() == a.size()
    var material: StandardMaterial3D
    var triangles := 0
    for i in mini(a.size(), b.size()):
        var mesh: ArrayMesh = a[i].mesh
        shared = shared and mesh == b[i].mesh and mesh.get_surface_count() == 1
        resources[mesh] = true
        var arrays := mesh.surface_get_arrays(0)
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
        triangles += indices.size() / 3
        if material == null:
            material = mesh.surface_get_material(0)
        shared = shared and mesh.surface_get_material(0) == material and not indices.is_empty()
        for color in colors:
            palette[color] = true
    _check(shared and resources.size() == 5 and triangles <= 800,
        "seis partes, cinco malhas indexadas, um material compartilhado, %s triângulos" % triangles)
    _check(material.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED and not material.emission_enabled
        and material.vertex_color_use_as_albedo and palette.size() >= 20, "mosaico opaco de faces pigmentadas")
    _check(not model.is_physics_processing() and not model.is_processing()
        and model.find_children("*", "CollisionObject3D", true, false).is_empty()
        and model.find_children("*", "Light3D", true, false).is_empty(), "nenhum polling, Light3D ou colisão no visual")


func _poses(model: Node3D, actor: Encounter) -> void:
    var hull := _envelope(model)
    var tremor := false
    for i in 75:
        model.set_pose(DT, &"windup", float(i) / 74.0)
        if i % 5 == 0:
            hull = hull.merge(_envelope(model))
        tremor = tremor or absf(model._body.rotation.z) > 0.006
    _check(model._body.position.y < 0.66 and model._wings[1].rotation.y > 0.71
        and model._lens.scale.x < 0.75 and tremor, "preparação baixa o mosaico, reúne placas e treme")
    var before: Transform3D = model._body.transform
    var yaw: float = model._wings[1].rotation.y
    model.set_pose(DT, &"refraction", 0.0)
    _check(model._body.position.y - before.origin.y < 0.13 and absf(model._wings[1].rotation.y - yaw) < 0.53,
        "refração parte da preparação, sem salto de pose")
    var opening := 0.0
    for i in range(1, 17):
        model.set_pose(DT, &"refraction", float(i) / 16.0)
        hull = hull.merge(_envelope(model))
        opening = maxf(opening, model._wings[1].rotation.z)
    _check(opening > 0.37, "impacto responde em menos de 0,28 s abrindo as placas")
    for i in 36:
        model.set_pose(DT, &"exposed", float(i) / 159.0)
        if i % 6 == 0:
            hull = hull.merge(_envelope(model))
    _check(model._wings[1].rotation.z < -0.49 and model._body.rotation.z < -0.094,
        "exposto tem queda lateral das placas, distinta de avanço ou defesa")
    actor.damaged.emit(6.0)
    var recoil: float = model._recoil
    var lean: float = model._body.rotation.x
    model.set_pose(DT, &"exposed", 0.25)
    var reacted: bool = model._body.rotation.x < lean - 0.04
    for i in 18:
        model.set_pose(DT, &"exposed", 0.30)
        hull = hull.merge(_envelope(model))
    _check(recoil > 0.75 and reacted and model._recoil < 0.01, "dano recua e a reação termina")
    print("Vitral envelope ativo: ", hull)
    _check(hull.position.y >= -0.001 and hull.end.y <= 2.34 and hull.position.x >= -1.12 and hull.end.x <= 1.12
        and hull.position.z >= -0.78 and hull.end.z <= 0.78, "silhueta fica acima do chão e no espaço reservado")
    for i in 20:
        model.set_pose(DT, &"windup", 0.90)
    actor.damaged.emit(5.0)
    model.set_pose(0.0, &"idle")
    _check(model._body.position.is_equal_approx(Visual.BODY_REST) and model._body.rotation.is_zero_approx()
        and model._recoil == 0.0 and model._wings[1].rotation.is_zero_approx() and get_processed_tweens().is_empty(),
        "suspensão desarma o aviso e recuo sem deixar Tween")
    for i in 20:
        model.set_pose(DT, &"exposed", 0.14)
    before = model._body.transform
    model.fall_finished.connect(func(): falls += 1)
    model.set_pose(0.0, &"dead")
    _check(model._falling and before == model._body.transform, "derrota inicia sem cortar a pose")
    paused = true
    await create_timer(0.14, true).timeout
    _check(model._body.transform == before and not model._settled, "derrota respeita pausa")
    paused = false
    for i in 48:
        await physics_frame
    _check(model._settled and model._body.scale.y < 0.72 and _envelope(model).position.y >= -0.001,
        "modelo se assenta em menos de 0,8 s sem furar o piso")
    before = model._body.transform
    model.set_pose(DT, &"idle")
    model.set_pose(0.0, &"dead")
    for i in 6:
        await physics_frame
    _check(model._body.transform == before and falls == 1 and get_processed_tweens().is_empty(), "pose final imóvel, queda termina e emite exatamente uma vez")


func _inside_render(at: Vector2, tris: PackedVector2Array) -> bool:
    for i in range(0, tris.size(), 3):
        if Geometry2D.point_is_inside_triangle(at, tris[i], tris[i + 1], tris[i + 2]):
            return true
    return false


func _cross_test(parent: Node3D) -> void:
    var cross := Visual.CrossVisual.new()
    var second := Visual.CrossVisual.new()
    parent.add_child(cross)
    root.add_child(second)
    var position := Vector3(-189.40, 17.0, 231.27)
    var l := Boss.CROSS_HALF_LENGTH
    var w := Boss.CROSS_HALF_WIDTH
    _check(not cross.visible and not cross.is_physics_processing() and not cross.is_processing(),
        "aviso nasce invisível e não processa por quadro")
    cross.set_cross(position, l, w, &"windup")
    second.set_cross(position, l, w, &"windup")
    var mesh: ArrayMesh = cross.mesh
    var material: ShaderMaterial = cross.material_override
    var arrays := mesh.surface_get_arrays(0)
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var tris := PackedVector2Array()
    var bounded := true
    for index in order:
        var p := points[index]
        tris.append(Vector2(p.x, p.z))
        bounded = bounded and Boss.cross_contains(position + Vector3(p.x, 0, p.z) * 0.99999, position, l, w)
    var exact := true
    for ix in range(-23, 24):
        for iz in range(-23, 24):
            var at := Vector2(float(ix) * 0.193 + 0.011, float(iz) * 0.193 + 0.027)
            exact = exact and _inside_render(at, tris) == Boss.cross_contains(position + Vector3(at.x, 0, at.y), position, l, w)
    _check(bounded and exact and mesh == second.mesh and mesh.get_surface_count() == 1 and order.size() == 30,
        "2.209 pontos conferem a área fixa com o dano; um lote compartilhado com 10 tris")
    _check(cross.global_basis.is_equal_approx(Basis.IDENTITY) and cross.global_position.is_equal_approx(position + Vector3.UP * 0.024)
        and mesh.get_aabb().size.x == l * 2.0 and mesh.get_aabb().size.z == l * 2.0,
        "cruz mundial alinhada aos eixos e a 0,024 do chão mesmo com pai rodado")
    # Parâmetros e cobertura do shader, não uma captura de GPU.
    var edge: Color = material.get_shader_parameter("edge_ink")
    var floor_color: Color = material.get_shader_parameter("floor_ink")
    var ratio := (edge.srgb_to_linear().get_luminance() + 0.05) / (floor_color.srgb_to_linear().get_luminance() + 0.05)
    var source := material.shader.code
    _check(ratio > 7.0 and "render_mode unshaded" in source and not "depth_test_disabled" in source
        and not "EMISSION" in source and not "TIME" in source and not "ALPHA" in source,
        "parâmetros de contorno têm contraste %.2f:1 e shader opaco sem relógio ou luz própria" % ratio)
    var transform := cross.global_transform
    cross.set_cross(position, l, w, &"windup", 0.0, 0.48)
    var begun: bool = cross.visible and cross.mesh == mesh and cross._animation != null \
        and material.get_shader_parameter("warning_progress") == 0.0
    for i in 10:
        await physics_frame
    var progress: float = material.get_shader_parameter("warning_progress")
    var same: Tween = cross._animation
    cross.set_cross(position, l, w, &"windup", 0.0, 0.48)
    _check(begun and progress > 0.18 and progress < 0.61 and cross._animation == same
        and progress == material.get_shader_parameter("warning_progress") and transform == cross.global_transform,
        "aviso cheio desde o primeiro quadro, progresso suave e sinal repetido não reinicia")
    paused = true
    await create_timer(0.14, true).timeout
    var frozen: bool = material.get_shader_parameter("warning_progress") == progress
    paused = false
    for i in 6:
        await physics_frame
    var resumed: float = material.get_shader_parameter("warning_progress")
    _check(frozen and resumed > progress and resumed < 1.0 and cross.mesh == mesh
        and transform == cross.global_transform and second.material_override.get_shader_parameter("warning_progress") == 0.0,
        "útil: pausa congela progresso, retoma sem encolher cruz ou alterar outra instância")
    cross.set_cross(position, l, w, &"refraction")
    var impact: ShaderMaterial = cross.material_override
    var no_remainder := cross._animation == null and not same.is_running()
    _check(cross.visible and cross.mesh == mesh and impact != material and impact.shader == material.shader
        and impact.get_shader_parameter("refraction") == true and material.get_shader_parameter("refraction") == false
        and impact.get_shader_parameter("edge_ink") == edge and impact.get_shader_parameter("floor_ink") == floor_color
        and no_remainder and "ribs * gaps" in source and "arrows * spine" in source,
        "refração troca barras e losango por forma, conserva paleta, malha e cancela o relógio de aviso")
    cross.clear_cross()
    cross.set_cross(position, l, w, &"windup", 0.0, 0.10)
    for i in 10:
        await physics_frame
    var completed: bool = is_equal_approx(material.get_shader_parameter("warning_progress"), 1.0)
    _check(completed and cross.visible and cross._animation == null and cross.mesh == mesh,
        "Tween chega ao centro e encerra mesmo se nenhum outro sinal chegar")
    cross.set_cross(position, l, w, &"windup", 0.21, 1.5)
    paused = true
    cross.clear_cross()
    await create_timer(0.07, true).timeout
    paused = false
    for i in 4:
        await physics_frame
    _check(not cross.visible and cross._animation == null and get_processed_tweens().is_empty(),
        "cancelar até durante pausa mata Tween imediatamente e não deixa aviso")
    cross.set_cross(position, l, w, &"windup", 0.77)
    _check(cross.visible and cross.mesh == mesh and cross._animation == null
        and is_equal_approx(material.get_shader_parameter("warning_progress"), 0.77),
        "chamada compatível com progresso explícito reapresenta a mesma malha, sem Tween")
    cross.set_cross(position, l, w, &"clear")
    _check(not cross.visible and not cross.is_processing() and not cross.is_physics_processing(),
        "fase clear compatível não deixa processamento no nó")
    cross.visibility_changed.connect(func():
        if cross.visible:
            cross.clear_cross())
    cross.set_cross(position, l, w, &"windup", 0.0, 1.2)
    for i in 4:
        await physics_frame
    _check(not cross.visible and cross._animation == null and get_processed_tweens().is_empty(),
        "cancelamento síncrono no primeiro show não deixa Tween em nó invisível")
    second.free()


func _run() -> void:
    var owner := Encounter.new()
    owner.position = Vector3(-30.0, 6.0, 440.0)
    owner.rotation.y = 0.61
    root.add_child(owner)
    var model := Visual.new()
    var clone := Visual.new()
    owner.add_child(model)
    root.add_child(clone)
    _asset_test(model, clone)
    await _cross_test(owner)
    await _poses(model, owner)
    owner.free()
    clone.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    print("Vitral visual: %d passaram, %d falharam" % [passes, failures])
    quit(int(failures != 0))
