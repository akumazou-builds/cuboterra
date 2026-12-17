extends SceneTree
## Geometria, uniforms e controle de estados reais. Amostra CPU do desenho, sem pixels da GPU.
const Visual = preload("res://scripts/entities/brocaco_visual.gd")
var failed := 0
var passed := 0


func _initialize() -> void:
    _run.call_deferred()


func _expect(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failed += int(not ok)
    passed += int(ok)


func _between(x: float, low: float, high: float) -> bool:
    return x >= low and x < high


func _mark(mode: int, amount: float, u: float, v: float) -> bool:
    match mode:
        1:
            return _between(fposmod(u * 3.0, 1.0), 0.11, 0.89) \
                and _between(v, 0.12, 0.88) and u < lerpf(0.14, 1.0, amount)
        2:
            return _between(u, 0.035, 0.965) and _between(v, 0.06, 0.94)
        3:
            var diagonal := 0.70 - 0.40 * u - (0.085 if u >= 0.55 else 0.0)
            return (_between(u, 0.075, 0.43) or _between(u, 0.58, 0.925)) and absf(v - diagonal) < 0.17
        _:
            return _between(u, 0.16, 0.80) and _between(v, 0.35, 0.65)


func _raster_model(mode: int, amount: float) -> Vector2i:
    var lit := 0
    var bands := 0
    var in_band := false
    for x in 96:
        var column := false
        for y in 64:
            var pixel := _mark(mode, amount, (x + 0.5) / 96.0, (y + 0.5) / 64.0)
            lit += int(pixel)
            column = column or pixel
        bands += int(column and not in_band)
        in_band = column
    return Vector2i(lit, bands)


func _luma(color: Color) -> float:
    var lin := color.srgb_to_linear()
    return Vector3(lin.r, lin.g, lin.b).dot(Vector3(0.2126, 0.7152, 0.0722))


func _check_ink(mat: ShaderMaterial) -> void:
    var code: String = mat.shader.code
    var q := _raster_model(0, 0.0)
    var first := _raster_model(1, 0.0)
    var middle := _raster_model(1, 0.5)
    var charged := _raster_model(1, 1.0)
    var dash := _raster_model(2, 0.0)
    var stunned := _raster_model(3, 0.0)
    _expect(first.y == 1 and middle.y == 2 and charged.y == 3 and first.x < middle.x and middle.x < charged.x
        and code.contains("fract(u * 3.0)") and code.contains("mix(0.14, 1.0, cue_fill)"),
        "aviso preenche até três módulos por olho, da caixa interna para fora")
    _expect(dash.y == 1 and stunned.y == 2 and dash.x > charged.x and dash.x > stunned.x * 3
        and _mark(3, 0.0, 0.17, 0.64) and not _mark(3, 0.0, 0.83, 0.64)
        and _mark(3, 0.0, 0.83, 0.28) and q.x < stunned.x and code.contains("abs(v - diagonal)"),
        "investida contínua, atordoamento com traço oblíquo partido, repouso discreto")
    var low := _luma(mat.get_shader_parameter("recess_ink"))
    var quiet := (_luma(mat.get_shader_parameter("quiet_ink")) + 0.05) / (low + 0.05)
    var ready := (_luma(mat.get_shader_parameter("ready_ink")) + 0.05) / (low + 0.05)
    var full := (_luma(mat.get_shader_parameter("burst_ink")) + 0.05) / (low + 0.05)
    _expect(quiet > 4.5 and ready >= 9.0 and full > ready and code.contains("shadows_disabled")
        and not code.contains("TIME") and not code.contains("EMISSION") and not code.contains("ALPHA")
        and not code.contains("depth_test_disabled"),
        "contraste nominal repouso/aviso/investida %.2f:1, %.2f:1 e %.2f:1 sem emissão ou piscar" %
        [quiet, ready, full])


func _check_boxes(lamp: MeshInstance3D) -> bool:
    var arrays := lamp.mesh.surface_get_arrays(0)
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var boxes := [AABB(), AABB()]
    var seen := [false, false]
    for p in vertices:
        var side := int(p.x > 0.0)
        boxes[side] = boxes[side].expand(p) if seen[side] else AABB(p, Vector3.ZERO)
        seen[side] = true
    var wanted := Vector3(0.13, 0.079, 0.036)
    return lamp.mesh.get_surface_count() == 1 and vertices.size() == 72 and seen.all(func(v: bool) -> bool: return v) \
        and boxes[0].size.is_equal_approx(wanted) and boxes[1].size.is_equal_approx(wanted) \
        and boxes[0].get_center().is_equal_approx(Vector3(-0.28, 0.10, -0.366)) \
        and boxes[1].get_center().is_equal_approx(Vector3(0.28, 0.10, -0.366))


func _snapshot(model: Node3D) -> Array:
    var snapshot := []
    for child: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
        snapshot.append([child.mesh.get_instance_id(), child.global_transform])
    return snapshot


func _state(mat: ShaderMaterial, mode: int, fill: float) -> bool:
    return mat.get_shader_parameter("cue_mode") == mode \
        and is_equal_approx(float(mat.get_shader_parameter("cue_fill")), fill)


func _run() -> void:
    var a := Visual.new()
    var b := Visual.new()
    a.position = Vector3(-215.0, 8.0, 443.0)
    a.rotation.y = 0.73
    root.add_child(a)
    root.add_child(b)
    var lamp: MeshInstance3D = a._lamp
    var own: ShaderMaterial = lamp.material_override
    var sibling: ShaderMaterial = b._lamp.material_override
    _expect(_check_boxes(lamp), "dois olhos mantêm 0,13 × 0,079 e o mesmo volume/posição")
    _expect(lamp.mesh == b._lamp.mesh and own != sibling and own.shader == sibling.shader
        and _state(own, 0, 0.0) and _state(sibling, 0, 0.0)
        and a.find_children("*", "Light3D", true, false).is_empty()
        and not a.is_processing() and not a.is_physics_processing(),
        "um shader comum, material local só nos dois olhos, sem novos nós de luz ou polling")
    _check_ink(own)
    var before := _snapshot(a)
    var source: Vector3 = a._drill.to_global(Vector3(0.018, 0.0, -1.2))
    var end: Vector3 = a._drill.to_global(Vector3(0.018, 0.0, 0.1))
    var ray := a.drill_hit_distance(source, end)
    var same_transform := true
    var monotone := true
    var last := -1.0
    var levels := {}
    for i in 121:
        var progress := i / 120.0
        a.set_pose(0.0, 0.0, &"windup", progress)
        var fill: float = own.get_shader_parameter("cue_fill")
        levels[fill] = true
        monotone = monotone and fill >= last and _state(own, 1, int(progress * 12.0) / 12.0)
        same_transform = same_transform and _snapshot(a) == before and a.drill_hit_distance(source, end) == ray
        last = fill
    _expect(monotone and levels.size() == 13 and last == 1.0
        and _state(sibling, 0, 0.0), "121 amostras de aviso: 13 valores discretos incluindo zero, sem afetar o outro ator")
    a.set_pose(0.0, 1.0, &"charge")
    var states := _state(own, 2, 0.0) and _snapshot(a) == before and a.drill_hit_distance(source, end) == ray
    a.set_pose(0.0, 0.0, &"stunned", 0.4)
    states = states and _state(own, 3, 0.0) and _snapshot(a) == before and a.drill_hit_distance(source, end) == ray
    a.set_pose(0.0, 0.0, &"recover", 0.4)
    states = states and _state(own, 0, 0.0) and _snapshot(a) == before and a.drill_hit_distance(source, end) == ray
    _expect(states and same_transform and ray > 0.0 and a.drill_hit_distance(source, source.lerp(end, 0.16)) < 0.0,
        "aviso, carga, atordoamento e recuperação só alteram tinta quando delta=0; broca e oclusão idênticas")
    a.set_pose(0.0, 0.0, &"windup", 0.50)
    # Marcadores artificiais detectam writes redundantes mesmo que o renderer descarte setter idêntico.
    own.set_shader_parameter("cue_mode", 99)
    own.set_shader_parameter("cue_fill", 0.123)
    a.set_pose(0.0, 0.0, &"windup", 0.53)
    var no_writes := _state(own, 99, 0.123)
    a.set_pose(0.0, 0.0, &"windup", 0.59)
    no_writes = no_writes and _state(own, 99, 7.0 / 12.0)
    a.set_pose(0.0, 0.0, &"idle", 0.0)
    _expect(no_writes and _state(own, 0, 0.0), "mesma faixa não reenvia uniforms, avanço escreve só preenchimento e idle zera")
    a.set_pose(0.0, 0.0, &"stunned", 0.2)
    paused = true
    await create_timer(0.12, true, true).timeout
    _expect(_state(own, 3, 0.0) and get_processed_tweens().is_empty(),
        "pausa mantém traço quebrado imóvel, sem relógio independente")
    paused = false
    a.set_pose(0.0, 0.0, &"dead")
    _expect(a._falling and _state(own, 3, 0.0) and lamp.visible, "morte preserva tinta e inicia apenas a queda original")
    for i in 48:
        await physics_frame
    _expect(a._death_finished and not lamp.visible and _state(own, 3, 0.0)
        and _state(sibling, 0, 0.0) and get_processed_tweens().is_empty(),
        "queda encerra e oculta visor sem Tween novo ou alteração em outro ator")
    b.free()
    a.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    print("Brocaço cue visual: %d passaram, %d falharam" % [passed, failed])
    quit(int(failed != 0))
