extends SceneTree
## Modelo real + topologia e parâmetros da deformação do leque. Sem janela/GPU.
const Visual = preload("res://scripts/entities/ardelume_visual.gd")
const DT := 1.0 / 60.0
var failures := 0
var finish := 0


class Actor extends Node3D:
    signal damaged(amount: float)


func _initialize() -> void:
    _run.call_deferred()


func _test(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failures += int(not ok)


func _bounds(model: Node3D) -> AABB:
    var result := AABB()
    var fresh := true
    var local := model.global_transform.affine_inverse()
    for part: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        var t := local * part.global_transform
        var vertices: PackedVector3Array = part.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
        for v in vertices:
            var p := t * v
            result = AABB(p, Vector3.ZERO) if fresh else result.expand(p)
            fresh = false
    return result


func _asset(model: Node3D, twin: Node3D) -> void:
    var a := model.find_children("*", "MeshInstance3D", true, false)
    var b := twin.find_children("*", "MeshInstance3D", true, false)
    var count := 0
    var surface: StandardMaterial3D
    var unique := {}
    var shared := a.size() == 11 and b.size() == a.size()
    for i in mini(a.size(), b.size()):
        var p: MeshInstance3D = a[i]
        var mesh: ArrayMesh = p.mesh
        var indices: PackedInt32Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
        count += indices.size() / 3
        unique[mesh] = true
        if surface == null:
            surface = mesh.surface_get_material(0)
        shared = shared and mesh == b[i].mesh and surface == mesh.surface_get_material(0) and mesh.get_surface_count() == 1
        shared = shared and p.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    _test(shared and unique.size() == 7 and count <= 800 and not surface.emission_enabled
        and surface.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED,
        "11 partes, 7 malhas e 1 material opaco compartilhado; %d tris" % count)
    _test(not model.is_processing() and not model.is_physics_processing()
        and model.find_children("*", "Light3D", true, false).is_empty()
        and model.find_children("*", "CollisionObject3D", true, false).is_empty(),
        "sem simulação própria, luz ou colisão na apresentação")


func _poses(model: Node3D, actor: Actor) -> void:
    var hull := _bounds(model)
    for i in 70:
        model.set_pose(DT, &"windup", float(i) / 69.0)
        if i % 6 == 0:
            hull = hull.merge(_bounds(model))
    _test(model._tail.rotation.x < -0.25 and model._tail.rotation.y > 0.34
        and model._crests[0].rotation.z < 0.065 and model._jaw.rotation.x > -0.052,
        "aviso fecha placas/mandíbula e recolhe cauda para a arrancada")
    var old_jaw: float = model._jaw.rotation.x
    model.set_pose(DT, &"sweep")
    _test(model._jaw.rotation.x < -0.16 and model._jaw.rotation.x > old_jaw - 0.27,
        "sopro abre a boca já no primeiro quadro sem cortar a transição")
    for i in 16:
        model.set_pose(DT, &"sweep", float(i) * 0.031)
        hull = hull.merge(_bounds(model))
    _test(model._jaw.rotation.x < -0.46 and model._tail.rotation.x > 0.115,
        "sopro estende cauda e abre cavidade da mandíbula")
    for i in 25:
        model.set_pose(DT, &"exposed", 0.23)
        if i % 6 == 0:
            hull = hull.merge(_bounds(model))
    _test(model._crests[0].rotation.z > 0.86 and model._crests[1].rotation.z < -0.86
        and model._body.position.y < Visual.BODY_HOME.y - 0.087,
        "recuperação deixa cristas abertas sobre núcleo âmbar e corpo baixo")
    actor.damaged.emit(8.0)
    var previous: float = model._body.rotation.x
    model.set_pose(DT, &"exposed", 0.38)
    var reacted: bool = model._body.rotation.x < previous - 0.035
    for i in 22:
        model.set_pose(DT, &"exposed", 0.38)
        hull = hull.merge(_bounds(model))
    _test(reacted and model._kick < 0.01, "dano gera recuo finito de tronco e mandíbula")
    print("Envelope ativo (inclui cauda): ", hull)
    _test(hull.position.y >= -0.001 and hull.position.x >= -0.90 and hull.end.x <= 0.90
        and hull.end.y <= 1.55 and hull.position.z >= -1.31 and hull.end.z <= 1.90,
        "quadrúpede cabe no envelope ativo sem atravessar o piso")
    for i in 23:
        model.set_pose(DT, &"windup", 0.84)
    actor.damaged.emit(4.0)
    model.set_pose(0.0, &"idle")
    _test(model._kick == 0.0 and model._body.position.is_equal_approx(Visual.BODY_HOME)
        and is_equal_approx(model._tail.rotation.x, 0.025) and is_equal_approx(model._jaw.rotation.x, -0.065),
        "suspender retira aviso/recuo e reassenta as quatro patas")
    model.fall_finished.connect(func(): finish += 1)
    var before: Transform3D = model._body.transform
    model.set_pose(0.0, &"dead")
    paused = true
    await create_timer(0.13, true).timeout
    _test(model._body.transform == before and finish == 0, "queda para durante a pausa")
    paused = false
    for i in 50:
        await physics_frame
    _test(model._body.position.y <= 0.381 and _bounds(model).position.y >= -0.001 and finish == 1,
        "queda termina acima do piso e aciona remoção pelo controlador")
    before = model._body.transform
    model.set_pose(0.0, &"dead")
    for i in 6:
        await physics_frame
    _test(model._body.transform == before and get_processed_tweens().is_empty() and finish == 1,
        "assentamento imóvel sem reiniciar o Tween ou emitir de novo")


func _check_reconstruction(fan: MeshInstance3D, at: Vector3, axis: Vector3, inner: float,
        outer: float, half_angle: float, track_inner: bool) -> bool:
    # Usa os dados reais UV dos vértices e os uniforms locais, com a mesma fórmula
    # do shader. Isto prova a forma parametrizada, não a renderização no driver.
    var mat: ShaderMaterial = fan.material_override
    var real_inner: float = mat.get_shader_parameter("radius_in")
    var real_outer: float = mat.get_shader_parameter("radius_out")
    var real_half: float = mat.get_shader_parameter("half_angle")
    var arrays := fan.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var max_radius := 0.0
    var min_radius := INF
    var extreme := 0.0
    var side := Vector3(axis.z, 0.0, -axis.x)
    for i in vertices.size():
        var theta := (2.0 * uv[i].x - 1.0) * real_half
        var r := lerpf(real_inner, real_outer, uv[i].y)
        var p := fan.global_transform * Vector3(sin(theta) * r, vertices[i].y, cos(theta) * r) - at
        var x := p.dot(side)
        var z := p.dot(axis)
        var length := Vector2(x, z).length()
        var angle := absf(atan2(x, z))
        if length > outer + 0.0002 or length < inner - 0.0002 or angle > half_angle + 0.0002:
            return false
        if p.y < 0.02 or p.y > 0.15:
            return false
        max_radius = maxf(max_radius, length)
        min_radius = minf(min_radius, length)
        extreme = maxf(extreme, angle)
    return absf(extreme - half_angle) < 0.0002 and absf(max_radius - outer) < 0.0002 \
        and (not track_inner or absf(min_radius - inner) < 0.0002)


func _warning_supports_full_fan(warning: ArrayMesh, reach: float, angle: float) -> bool:
    var arrays := warning.surface_get_arrays(0)
    var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    # Cada triângulo deve ligar o centro a um trecho consecutivo do arco.
    # Amostra o interior real dos triângulos, nunca a área sem geometria.
    if order.size() != 96:
        return false
    for i in 32:
        var a := uv[order[i * 3]]
        var b := uv[order[i * 3 + 1]]
        var c := uv[order[i * 3 + 2]]
        if a.y != 0.0 or b.y != 1.0 or c.y != 1.0 \
                or not is_equal_approx(b.x, i / 32.0) or not is_equal_approx(c.x, (i + 1) / 32.0):
            return false
        var a_edge := (2.0 * b.x - 1.0) * angle
        var b_edge := (2.0 * c.x - 1.0) * angle
        var from := Vector2(sin(a_edge), cos(a_edge)) * reach
        var to := Vector2(sin(b_edge), cos(b_edge)) * reach
        for r in range(1, 11):
            for t in range(0, 11):
                var sample := from.lerp(to, t / 10.0) * (r / 10.0)
                if sample.length() > reach + 0.00001 or absf(atan2(sample.x, sample.y)) > angle + 0.00001:
                    return false
    return true


func _luminance(color: Color) -> float:
    var lin := color.srgb_to_linear()
    return Vector3(lin.r, lin.g, lin.b).dot(Vector3(0.2126, 0.7152, 0.0722))


func _check_shader_assembly(fan: MeshInstance3D) -> void:
    # Parâmetros e fonte do shader; o driver dummy não produz pixels.
    var mat: ShaderMaterial = fan.material_override
    var code: String = mat.shader.code
    var rim: Color = mat.get_shader_parameter("rim_color")
    var low: Color = mat.get_shader_parameter("dark_color")
    var bright: Color = mat.get_shader_parameter("crest_color")
    var contrast := (_luminance(rim) + 0.05) / (_luminance(low) + 0.05)
    _test(contrast >= 8.0 and _luminance(bright) > _luminance(rim)
        and code.contains("step(0.29, edge)") and code.contains("step(0.89, edge)")
        and code.contains("min(lateral, (1.0 - UV.y) * radius_out)"),
        "duas laterais e arco de contorno fixo, duas tintas (contraste nominal %.2f:1)" % contrast)
    _test(code.contains("if (hatch >= 0.27)") and code.contains("strand * (0.54 + 0.38 * front)")
        and code.contains("dot(ground, ground) < radius_in * radius_in")
        and code.contains("step(0.75 + 0.17 * tooth, UV.y)")
        and not code.contains("ALPHA") and not code.contains("TIME")
        and not code.contains("depth_test_disabled"),
        "intervalos deixam ver o piso; crista dentada corta o raio interno sem desenhar na área segura")


func _fan(actor: Actor) -> void:
    var f := Visual.FanVisual.new()
    actor.add_child(f)
    var twin := Visual.FanVisual.new()
    root.add_child(twin)
    var at := Vector3(-210.25, 22.0, 36.71)
    var heading := Vector3.RIGHT
    var half_angle := 0.44
    _test(not f.visible and not f.is_physics_processing() and not f.is_processing(), "aviso oculto por padrão, sem relógio próprio")
    f.set_warning(at, heading, 5.75, half_angle, 1.28)
    twin.set_warning(at, heading, 4.9, half_angle)
    var warning: ArrayMesh = f.mesh
    _test(f.visible and warning == twin.mesh and warning.get_surface_count() == 1
        and _check_reconstruction(f, at, heading, 0.0, 5.75, half_angle, true)
        and _warning_supports_full_fan(warning, 5.75, half_angle),
        "primeiro quadro: leque completo de 32 tris, 3.520 amostras dentro do alcance e dos lados")
    var mat: ShaderMaterial = f.material_override
    _test(mat.get_shader_parameter("travel") == 0.0 and mat.get_shader_parameter("crest") == false
        and f._animation != null and f.get_child_count() == 0 and not f.is_processing() and not f.is_physics_processing(),
        "1,28 s começam no aviso, uma única malha/material sem filhos ou processamento por nó")
    _check_shader_assembly(f)
    for i in 9:
        await physics_frame
    var moving: float = mat.get_shader_parameter("travel")
    var same_clock: Tween = f._animation
    f.set_warning(at, heading * 2.0, 5.75, half_angle, 1.28)
    _test(f._animation == same_clock and mat.get_shader_parameter("travel") == moving,
        "anúncio idêntico em andamento preserva o relógio e a tinta")
    paused = true
    await create_timer(0.15, true, true).timeout
    _test(moving > 0.0 and moving < 1.0 and mat.get_shader_parameter("travel") == moving and f.mesh == warning,
        "pausa congela a frente interna sem recortar o contorno ou avançar tempo")
    paused = false
    for i in 6:
        await physics_frame
    _test(f._animation == same_clock and mat.get_shader_parameter("travel") > moving
        and _check_reconstruction(f, at, heading, 0.0, 5.75, half_angle, true),
        "retomar continua o mesmo avanço sem alterar origem, raio ou ângulo único")
    var crest: ArrayMesh
    var shapes := true
    for axis: Vector3 in [Vector3.LEFT, Vector3.RIGHT, Vector3.FORWARD, Vector3.BACK]:
        for i in 9:
            var inner := 0.1 + i * 0.61
            f.set_sweep(at, axis, inner, inner + 0.58, half_angle, float(i) * 0.125)
            if crest == null:
                crest = f.mesh
            shapes = shapes and f.mesh == crest and _check_reconstruction(f, at, axis, inner, inner + 0.58, half_angle, true)
    var crest_ids: PackedInt32Array = crest.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
    _test(shapes and crest != warning and crest.get_surface_count() == 1 and crest_ids.size() == 576
        and f._animation == null and not same_clock.is_valid() and mat.get_shader_parameter("crest") == true
        and mat.get_shader_parameter("travel") == 1.0,
        "36 arcos de 192 tris seguem raios e avanço do sinal, sem novos Tweens")
    var unclipped: bool = f.custom_aabb.size.x >= 10.0 and f.material_override != twin.material_override \
        and f.material_override.shader == twin.material_override.shader
    f.clear()
    var cleared: bool = not f.visible and mat.get_shader_parameter("crest") == false and mat.get_shader_parameter("travel") == 0.0
    f.set_warning(at, heading, 5.75, half_angle)
    _test(unclipped and cleared and f.visible and f.mesh == warning,
        "AABB abrange a deformação; material isolado, shader compartilhado e limpeza reversível")
    f.set_sweep(at, Vector3.ZERO, 0.52, 0.70, 0.71, 0.58)
    _test(not f.visible, "aviso rejeita direção sem XZ")
    f.set_warning(at, heading, 5.75, half_angle, 0.08)
    for i in 9:
        await physics_frame
    _test(f.visible and f._animation == null and mat.get_shader_parameter("travel") == 1.0 and f.mesh == warning,
        "ao terminar, só a tinta final fica; sem Tween contínuo à espera da batida")
    f.clear()
    f.visibility_changed.connect(func():
        if f.visible:
            f.clear())
    f.set_warning(at, heading, 5.75, half_angle, 1.28)
    _test(not f.visible and f._animation == null and mat.get_shader_parameter("travel") == 0.0,
        "saída síncrona na visibilidade não deixa nascer um Tween órfão")
    twin.set_warning(at, heading, 5.75, half_angle, 1.28)
    var detached_clock: Tween = twin._animation
    root.remove_child(twin)
    var canceled_on_exit: bool = twin._animation == null and not detached_clock.is_valid() and not twin.visible
    # SceneTree ainda pode enumerar referências inválidas no quadro do sinal.
    var has_live_clock := get_processed_tweens().any(func(tween: Tween) -> bool: return tween.is_valid())
    _test(canceled_on_exit and not has_live_clock,
        "sair da árvore cancela preparação, sem relógio ou efeito oculto")
    twin.free()


func _run() -> void:
    var actor := Actor.new()
    actor.position = Vector3(-20.0, 7.0, -110.0)
    actor.rotation.y = 0.61
    root.add_child(actor)
    var model := Visual.new()
    var twin := Visual.new()
    actor.add_child(model)
    root.add_child(twin)
    _asset(model, twin)
    await _fan(actor)
    await _poses(model, actor)
    actor.free()
    twin.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    quit(int(failures != 0))
