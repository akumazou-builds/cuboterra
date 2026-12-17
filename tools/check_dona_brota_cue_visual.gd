extends SceneTree
## Verifica geometria, parâmetros e relógio reais. Oracle do shader em CPU; sem pixels de GPU.
const Visual = preload("res://scripts/entities/dona_brota_visual.gd")
const RADIUS := 1.35
const POINT := Vector3(-213.5, 15.0, 442.5)
var failed := 0
var passed := 0


func _initialize() -> void:
    _run.call_deferred()


func _expect(ok: bool, label: String) -> void:
    print("PASS " if ok else "FAIL ", label)
    failed += int(not ok)
    passed += int(ok)


func _polygon(node: MeshInstance3D, point: Vector3, radius: float) -> bool:
    var arrays := node.mesh.surface_get_arrays(0)
    var v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var tris: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    if v.size() != 25 or tris.size() != 72 or v[0] != Vector3.ZERO:
        return false
    for i in 24:
        var a := i + 1
        var b := (i + 1) % 24 + 1
        if tris[i * 3] != 0 or tris[i * 3 + 1] != a or tris[i * 3 + 2] != b:
            return false
        var angle := TAU * i / 24.0
        var edge := Vector3(cos(angle) * radius, Visual.RootWarning.FLOOR_GAP, sin(angle) * radius)
        if ((node.global_transform * v[a]) - point).distance_to(edge) > 0.00005:
            return false
        for j in range(11):
            for k in range(11):
                var by_arc := v[a].lerp(v[b], j / 10.0)
                var offset := node.global_transform * (by_arc * (k / 10.0)) - point
                if Vector2(offset.x, offset.z).length() > radius + 0.00005 \
                        or absf(offset.y - Visual.RootWarning.FLOOR_GAP) > 0.00005:
                    return false
    return true


func _mark(angle: float, radius: float, travel: float, rim: float) -> int:
    if radius >= rim:
        return 1 if radius < 0.88 or radius >= 0.96 else 2
    if radius < 0.115:
        return 0
    var across := (fposmod(angle * 0.95492966 + 0.16 + 0.36 * radius, 1.0) - 0.5) * 1.04719755 * radius
    var bud := lerpf(0.64, 0.25, travel)
    var diamond := absf(radius - bud) / 0.102 + absf(across - 0.016) / 0.058
    if diamond < 1.0:
        return 3
    if radius >= bud - 0.07 and absf(across) < lerpf(0.031, 0.021, radius):
        return 4
    return 0


func _check_ink(mat: ShaderMaterial) -> void:
    var rim: float = mat.get_shader_parameter("rim_start")
    var color: Color = mat.get_shader_parameter("rim_ink")
    var shade: Color = mat.get_shader_parameter("dark_ink")
    var bright := color.srgb_to_linear()
    var deep := shade.srgb_to_linear()
    var luma := Vector3(0.2126, 0.7152, 0.0722)
    var contrast := (Vector3(bright.r, bright.g, bright.b).dot(luma) + 0.05) \
        / (Vector3(deep.r, deep.g, deep.b).dot(luma) + 0.05)
    var code: String = mat.shader.code
    var border_fixed := is_equal_approx(rim, 0.835) and contrast >= 10.0 \
        and code.contains("if (radius >= rim_start)") and code.contains("soil = VERTEX.xz;") \
        and code.contains("step(0.88, radius) * (1.0 - step(0.96, radius))")
    for i in 24:
        var angle := TAU * i / 24.0
        for t in [0.0, 0.13, 0.31, 0.47, 0.62, 0.78, 0.94, 1.0]:
            border_fixed = border_fixed and _mark(angle, 0.85, t, rim) == 1 \
                and _mark(angle, 0.92, t, rim) == 2 and _mark(angle, 0.98, t, rim) == 1
    _expect(border_fixed, "contorno duplo fixo desde já e contraste nominal %.2f:1" % contrast)
    var inward := code.contains("mix(0.64, 0.25, travel)") and code.contains("diamond < 1.0") \
        and code.contains("discard;") and not code.contains("TIME") and not code.contains("ALPHA") \
        and not code.contains("EMISSION") and not code.contains("depth_test_disabled")
    for lane in 6:
        for t in [0.0, 0.25, 0.50, 0.75, 1.0]:
            var bud := lerpf(0.64, 0.25, t)
            var angle := (lane + 0.5 + 0.016 / (1.04719755 * bud) - 0.16 - 0.36 * bud) / 0.95492966
            inward = inward and bud + 0.102 < rim and bud - 0.102 > 0.115 \
                and _mark(angle, bud, t, rim) == 3 and _mark(angle, 0.10, t, rim) == 0
    _expect(inward, "seis brotos chegam ao centro sem cobrir a borda ou apagar o chão entre raízes")


func _run() -> void:
    var parent := Node3D.new()
    parent.position = Vector3(6.0, 4.4, 9.2)
    parent.rotation.y = 0.44
    root.add_child(parent)
    var cue := Visual.RootWarning.new()
    var peer := Visual.RootWarning.new()
    parent.add_child(cue)
    root.add_child(peer)
    var mat: ShaderMaterial = cue.material_override
    var alt: ShaderMaterial = peer.material_override
    _expect(not cue.visible and cue._animation == null and not cue.is_processing() and not cue.is_physics_processing()
        and cue.get_child_count() == 0 and cue.mesh == peer.mesh and cue.mesh.get_surface_count() == 1
        and mat != alt and mat.shader == alt.shader and cue.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF,
        "um nó e uma superfície compartilhada; pigmento por aviso, sem polling, luz ou sombra")
    cue.set_warning(POINT, RADIUS, 1.10)
    peer.set_warning(POINT + Vector3.LEFT, 0.71, 0.0)
    var warning_mesh: ArrayMesh = cue.mesh
    _expect(cue.visible and mat.get_shader_parameter("travel") == 0.0 and _polygon(cue, POINT, RADIUS)
        and _polygon(peer, POINT + Vector3.LEFT, 0.71),
        "primeiro quadro: anel de 24 segmentos, 2.904 amostras na área real do sinal incl. pai rodado")
    _check_ink(mat)
    for i in 11:
        await physics_frame
    var frame := cue.global_transform
    var clock: Tween = cue._animation
    var moving: float = mat.get_shader_parameter("travel")
    cue.set_warning(POINT, RADIUS, 1.10)
    _expect(clock != null and cue._animation == clock and moving > 0.0 and moving < 1.0 and cue.mesh == warning_mesh
        and mat.get_shader_parameter("travel") == moving and alt.get_shader_parameter("travel") == 0.0,
        "1,10 s de movimento monotônico, anúncio idêntico preserva malha e relógio; material de outro aviso isolado")
    paused = true
    await create_timer(0.15, true, true).timeout
    _expect(mat.get_shader_parameter("travel") == moving and cue.global_transform == frame and cue._animation == clock,
        "em pausa, centro, raio e fase interna ficam congelados")
    paused = false
    for i in 9:
        await physics_frame
    _expect(mat.get_shader_parameter("travel") > moving and cue.global_transform == frame and cue.mesh == warning_mesh
        and _polygon(cue, POINT, RADIUS),
        "retoma o mesmo avanço sem escalar, trocar ou mover a área do golpe")
    cue.clear()
    _expect(not clock.is_valid() and cue._animation == null and not cue.visible and mat.get_shader_parameter("travel") == 0.0,
        "clear retira anúncio e relógio antes do impacto separado")
    cue.set_warning(POINT, RADIUS, 0.08)
    for i in 9:
        await physics_frame
    cue.set_warning(POINT, RADIUS, 0.08)
    _expect(cue.visible and cue._animation == null and mat.get_shader_parameter("travel") == 1.0,
        "aviso completo permanece firme, sem ciclo ou reinício à espera do impacto")
    cue.set_warning(POINT, NAN, 1.10)
    _expect(not cue.visible and cue._animation == null, "raio inválido limpa sem enfileirar animação")
    cue.visibility_changed.connect(func():
        if cue.visible:
            cue.clear())
    cue.set_warning(POINT, RADIUS, 1.10)
    _expect(not cue.visible and cue._animation == null and mat.get_shader_parameter("travel") == 0.0,
        "cancelamento reentrante da visibilidade não deixa Tween órfão")
    peer.set_warning(POINT, RADIUS, 1.10)
    var leaving: Tween = peer._animation
    root.remove_child(peer)
    _expect(leaving != null and not leaving.is_valid() and peer._animation == null and not peer.visible
        and not get_processed_tweens().any(func(tween: Tween) -> bool: return tween.is_valid()),
        "saída da árvore cancela antes de esconder e não mantém relógio válido")
    root.add_child(peer)
    peer.set_warning(POINT, RADIUS, 0.0)
    _expect(peer.visible and peer.mesh == warning_mesh and _polygon(peer, POINT, RADIUS),
        "reentrada reaproveita malha e aplica ponto e raio sem estado preso")
    peer.free()
    parent.free()
    var audio := root.get_node_or_null("Sfx")
    if audio != null:
        audio.stop_playback()
    await create_timer(0.20, true).timeout
    print("Dona Brota aviso visual: %d passaram, %d falharam" % [passed, failed])
    quit(int(failed != 0))
