extends Node3D
## Sentinela das comportas em madeira úmida, pedra e cobre oxidado. Frente -Z.

signal fall_finished

const STONE := Color("#485456")
const STONE_LIT := Color("#658080")
const OAK := Color("#665044")
const OAK_LIGHT := Color("#886548")
const OAK_DARK := Color("#493f3a")
const COPPER := Color("#ae7752")
const PATINA := Color("#487b70")
const PATINA_LIGHT := Color("#78a493")
const BRASS := Color("#dab781")
const EYE := Color("#ebd4a6")
const WET_OAK := Color("#414644")
const WET_EDGE := Color("#6d8279")
const ALGA := Color("#52644d")
const ALGA_DARK := Color("#374c40")
const BRASS_OLD := Color("#9f8c68")
const TORSO_HOME := Vector3(0.0, 0.48, 0.0)
const OPEN := 0.34
const FALL_SECONDS := 0.72

static var _parts: Array[ArrayMesh] = []
var _torso: MeshInstance3D
var _crown: MeshInstance3D
var _valve: MeshInstance3D
var _gates: Array[MeshInstance3D] = []
var _clock := 0.0
var _kick := 0.0
var _sinking := false


func _ready() -> void:
    if _parts.is_empty():
        _build()
    _part(self, &"Pillars", Vector3.ZERO, 0)
    _torso = _part(self, &"Frame", TORSO_HOME, 1)
    _crown = _part(_torso, &"Cap", Vector3(0.0, 1.20, -0.035), 2)
    _valve = _part(_torso, &"Wheel", Vector3(0.0, 0.73, -0.315), 3)
    for i in 2:
        var side := -1.0 if i == 0 else 1.0
        var gate := _part(_torso, &"LeftGate" if i == 0 else &"RightGate", Vector3(side * 0.59, 0.19, -0.39), 4)
        if i == 1:
            gate.scale.x = -1.0
        gate.rotation.y = -side * OPEN
        _gates.append(gate)
    var owner_node := get_parent()
    if owner_node.has_signal("damaged"):
        owner_node.connect("damaged", damaged)


func damaged(amount: float) -> void:
    if not _sinking and amount > 0.0:
        _kick = maxf(_kick, lerpf(0.33, 1.0, clampf(amount / 9.0, 0.0, 1.0)))


## Apenas o encontro conduz poses. Uma pose neutra com delta zero cancela a preparação.
func set_pose(delta: float, phase: StringName, progress: float = 0.0) -> void:
    if not is_node_ready() or _sinking:
        return
    if phase == &"dead":
        _fall()
        return
    var dt := clampf(delta, 0.0, 0.10)
    if dt == 0.0:
        if phase == &"idle":
            _neutral()
        return
    var p := clampf(progress, 0.0, 1.0)
    _clock = fposmod(_clock + dt * 1.85, TAU)
    var dip := sin(_clock) * 0.015
    var lean := sin(_clock + 0.44) * 0.016
    var roll := 0.0
    var gate := OPEN
    var wheel := 0.0
    var visor := 0.0
    var tremor := 0.0
    var response := 17.0
    match phase:
        &"windup":
            var tension := smoothstep(0.03, 0.78, p)
            tremor = smoothstep(0.48, 0.9, p) * sin(p * TAU * 5.0)
            dip += 0.12 * tension
            lean -= 0.12 * tension
            gate = lerpf(OPEN, 0.018, tension) + tremor * 0.024
            wheel = 0.65 * tension
            visor = 0.11 * tension
        &"wave", &"surge":
            var force := 1.0 - smoothstep(0.13, 0.94, p)
            dip -= force * 0.045
            lean += 0.22 * force
            gate = 1.09 + force * 0.25
            wheel = 0.65 + smoothstep(0.0, 0.74, p) * 1.26
            visor = -0.11 * force
            response = 29.0
        &"exposed":
            var spent := 1.0 - smoothstep(0.75, 1.0, p)
            dip += 0.16 * spent
            gate = lerpf(OPEN, 1.19, spent)
            lean += 0.075 * spent
            roll -= 0.075 * spent
            wheel = 1.91 * spent
            visor = 0.21 * spent
    lean -= _kick * 0.24
    roll += _kick * 0.15
    dip += _kick * 0.037
    _kick *= exp(-22.0 * dt)
    var blend := 1.0 - exp(-response * dt)
    _torso.position.y = lerpf(_torso.position.y, TORSO_HOME.y - dip, blend)
    _torso.rotation = _torso.rotation.lerp(Vector3(lean, tremor * 0.020, roll), blend)
    _crown.rotation.x = lerpf(_crown.rotation.x, visor, blend)
    _valve.rotation.z = lerpf(_valve.rotation.z, wheel, blend)
    for i in 2:
        var sign_x := 1.0 if i == 0 else -1.0
        var flap := _gates[i]
        flap.rotation.y = lerpf(flap.rotation.y, sign_x * gate, blend)


func _neutral() -> void:
    _clock = 0.0
    _kick = 0.0
    _torso.position = TORSO_HOME
    _torso.rotation = Vector3.ZERO
    _crown.rotation = Vector3.ZERO
    _valve.rotation = Vector3.ZERO
    _gates[0].rotation.y = OPEN
    _gates[1].rotation.y = -OPEN


func _fall() -> void:
    _sinking = true
    var tween := create_tween().set_parallel()
    tween.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    tween.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
    tween.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
    tween.tween_property(_torso, "position", Vector3(0.045, 0.35, 0.075), 0.64)
    tween.tween_property(_torso, "scale", Vector3(0.98, 0.75, 0.95), 0.64)
    tween.tween_property(_torso, "rotation", Vector3(-0.29, 0.05, -0.19), 0.64)
    tween.tween_property(_crown, "rotation:x", 0.35, 0.49).set_delay(0.08)
    tween.tween_property(_gates[0], "rotation:y", 0.52, 0.52)
    tween.tween_property(_gates[1], "rotation:y", -0.76, 0.50).set_delay(0.11)
    tween.tween_property(_valve, "rotation:z", -0.16, 0.25).set_delay(0.33)
    tween.tween_callback(fall_finished.emit).set_delay(FALL_SECONDS)


static func _part(parent: Node3D, label: StringName, at: Vector3, part: int) -> MeshInstance3D:
    var mesh := MeshInstance3D.new()
    mesh.name = label
    mesh.position = at
    mesh.mesh = _parts[part]
    mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(mesh)
    return mesh


static func _build() -> void:
    var mat := StandardMaterial3D.new()
    mat.resource_name = "Barão das Comportas | madeira, cobre e pedra"
    mat.vertex_color_use_as_albedo = true
    mat.vertex_color_is_srgb = true
    mat.roughness = 0.94
    mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

    var s := _surface(mat)
    for side in [-1.0, 1.0]:
        _box(s, Vector3(side * 0.40, 0.13, -0.035), Vector3(0.47, 0.26, 0.67), STONE)
        _box(s, Vector3(side * 0.40, 0.30, 0.025), Vector3(0.33, 0.28, 0.42), STONE_LIT)
        _box(s, Vector3(side * 0.40, 0.26, -0.25), Vector3(0.39, 0.12, 0.09), PATINA)
        _inlay(s, Vector3(side * 0.47, 0.085, -0.374), Vector2(0.25, 0.045), ALGA_DARK)
    _box(s, Vector3(0.0, 0.42, 0.08), Vector3(1.05, 0.18, 0.51), STONE)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.0, 0.64, 0.07), Vector3(1.09, 1.16, 0.50), OAK_DARK)
    _box(s, Vector3(0.0, 0.28, -0.14), Vector3(1.20, 0.13, 0.36), STONE)
    _box(s, Vector3(0.0, 1.10, -0.16), Vector3(1.26, 0.18, 0.44), STONE_LIT)
    for side in [-1.0, 1.0]:
        _box(s, Vector3(side * 0.59, 0.63, 0.0), Vector3(0.24, 0.95, 0.62), STONE)
        _box(s, Vector3(side * 0.66, 0.52, -0.33), Vector3(0.145, 0.60, 0.13), PATINA)
        _box(s, Vector3(side * 0.53, 0.18, -0.31), Vector3(0.16, 0.15, 0.14), COPPER)
    _box(s, Vector3(0.0, 0.66, -0.22), Vector3(0.58, 0.72, 0.14), PATINA)
    _box(s, Vector3(0.0, 0.39, -0.29), Vector3(0.55, 0.067, 0.07), COPPER)
    _cache(s)

    s = _surface(mat)
    # Chapéu de pedra escalonado, vigia de cobre e um único corte claro para cada olho.
    _box(s, Vector3(0.0, 0.085, 0.0), Vector3(0.88, 0.24, 0.57), STONE)
    _box(s, Vector3(0.0, 0.24, 0.045), Vector3(0.68, 0.19, 0.44), STONE_LIT)
    _box(s, Vector3(0.0, 0.37, 0.06), Vector3(0.49, 0.08, 0.34), PATINA)
    _box(s, Vector3(0.0, 0.13, -0.285), Vector3(0.65, 0.118, 0.07), OAK_DARK)
    for side in [-1.0, 1.0]:
        _box(s, Vector3(side * 0.174, 0.13, -0.32), Vector3(0.18, 0.064, 0.034), EYE)
    _box(s, Vector3(0.0, 0.06, -0.32), Vector3(0.12, 0.21, 0.076), COPPER)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3.ZERO, Vector3(0.29, 0.29, 0.094), COPPER)
    _box(s, Vector3(0.0, 0.0, -0.074), Vector3(0.42, 0.075, 0.080), BRASS)
    _box(s, Vector3(0.0, 0.0, -0.074), Vector3(0.075, 0.42, 0.074), BRASS)
    for side in [-1.0, 1.0]:
        _box(s, Vector3(side * 0.174, 0.0, -0.097), Vector3(0.063, 0.115, 0.07), PATINA_LIGHT)
        _box(s, Vector3(0.0, side * 0.169, -0.097), Vector3(0.118, 0.065, 0.064), PATINA_LIGHT)
    _cache(s)

    s = _surface(mat)
    # Origem na dobradiça, tábuas até o centro; a outra folha usa a mesma malha espelhada.
    for k in 3:
        var color := OAK_LIGHT if k == 1 else OAK
        var x := 0.107 + k * 0.179
        _box(s, Vector3(x, 0.42 + 0.014 * (2 - k), 0.018),
                Vector3(0.177, 0.80 - 0.036 * k, 0.14), color)
    # A faixa irregular de madeira saturada cruza as tábuas sem acrescentar caixas.
    _inlay(s, Vector3(0.267, 0.129, -0.055), Vector2(0.465, 0.069), WET_OAK)
    _inlay(s, Vector3(0.389, 0.169, -0.057), Vector2(0.212, 0.033), ALGA)
    for y in [0.20, 0.64]:
        _box(s, Vector3(0.27, y, -0.057), Vector3(0.51, 0.075, 0.068), PATINA)
        _inlay(s, Vector3(0.274, y + 0.032, -0.094), Vector2(0.429, 0.014), WET_EDGE)
        _box(s, Vector3(0.093, y, -0.096), Vector3(0.105, 0.108, 0.035), COPPER)
        _inlay(s, Vector3(0.476, y, -0.094), Vector2(0.040, 0.043), BRASS_OLD)
    _box(s, Vector3(0.508, 0.411, -0.073), Vector3(0.076, 0.17, 0.09), COPPER)
    _anchor_badge(s)
    _cache(s)


## Emblema de latão rebatido na própria folha, longe da geometria da onda.
static func _anchor_badge(s: SurfaceTool) -> void:
    const X := 0.280
    _inlay(s, Vector3(X, 0.428, -0.087), Vector2(0.029, 0.145), BRASS)
    _inlay(s, Vector3(X, 0.464, -0.089), Vector2(0.113, 0.026), BRASS_OLD)
    _inlay(s, Vector3(X, 0.354, -0.088), Vector2(0.123, 0.030), BRASS_OLD)
    _inlay(s, Vector3(X, 0.518, -0.090), Vector2(0.053, 0.018), BRASS)
    for side in [-1.0, 1.0]:
        _inlay(s, Vector3(X + side * 0.025, 0.503, -0.089), Vector2(0.018, 0.035), BRASS_OLD)
        _inlay(s, Vector3(X + side * 0.071, 0.374, -0.088), Vector2(0.027, 0.056), BRASS_OLD)


static func _surface(mat: StandardMaterial3D) -> SurfaceTool:
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    s.set_material(mat)
    return s


static func _cache(s: SurfaceTool) -> void:
    s.index()
    _parts.append(s.commit())


## Pigmento voltado à frente, com uma única quadra indexada no portão.
static func _inlay(s: SurfaceTool, at: Vector3, size: Vector2, tint: Color) -> void:
    var half := size * 0.5
    var a := at + Vector3(-half.x, -half.y, 0.0)
    var b := at + Vector3(half.x, -half.y, 0.0)
    var c := at + Vector3(half.x, half.y, 0.0)
    var d := at + Vector3(-half.x, half.y, 0.0)
    s.set_color(tint)
    s.set_normal(Vector3.FORWARD)
    for point: Vector3 in [a, b, c, a, c, d]:
        s.add_vertex(point)


static func _box(s: SurfaceTool, at: Vector3, size: Vector3, tint: Color) -> void:
    var primitive := BoxMesh.new()
    primitive.size = size
    var arrays := primitive.get_mesh_arrays()
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    s.set_color(tint)
    for i in order:
        s.set_normal(normals[i])
        s.add_vertex(at + points[i])


## Faixa e crista derivadas dos sinais do golpe, sem relógio próprio.
class WaveVisual extends MeshInstance3D:
    const WATER_GAP := 0.029
    const CHEVRON_TRAVEL := 0.135
    const SHADE := Color("#16413f")
    const SHOAL := Color("#589e99")
    const FOAM := Color("#e0f6e5")
    const PROGRAM := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform bool crest = false;
uniform float travel = 0.0;
uniform float arrow_shift = 0.135;
uniform vec4 deep_ink : source_color;
uniform vec4 shoal_ink : source_color;
uniform vec4 foam_ink : source_color;
varying vec2 course;

void vertex() {
    if (!crest) {
        // UV.x só é 1 nos quatro sinais internos. As bordas nunca se movem.
        VERTEX.z += UV.x * travel * arrow_shift;
    }
    course = VERTEX.xz;
}

void fragment() {
    if (crest) {
        // Perfil de espuma quebrada sobre as três facetas. Não é uma parede.
        float tooth = step(0.40, fract((course.x + 1.0) * 4.0));
        float lip = step(0.17, course.y) * (1.0 - step(0.50 + 0.25 * tooth, course.y));
        float fore = smoothstep(0.69, 1.0, course.y);
        vec3 current = mix(deep_ink.rgb, shoal_ink.rgb, COLOR.r * (0.84 - travel * 0.08));
        ALBEDO = mix(mix(current, deep_ink.rgb, fore * 0.82), foam_ink.rgb, lip * 0.97);
    } else if (UV.x > 0.5) {
        ALBEDO = foam_ink.rgb;
    } else {
        // Um friso estreito contrasta com a borda escura e fixa.
        float lateral = (1.0 - abs(course.x)) / 0.17;
        float cap = min(course.y, 1.0 - course.y) / 0.023;
        float border = min(lateral, cap);
        float accent = step(0.29, border) * (1.0 - step(0.80, border));
        ALBEDO = mix(deep_ink.rgb, foam_ink.rgb, accent);
    }
}
"""
    static var _shared_material: ShaderMaterial
    static var _warning: ArrayMesh
    static var _crest: ArrayMesh
    var _ink: ShaderMaterial
    var _animation: Tween
    var _is_crest := false
    var _leaving := false

    func _init() -> void:
        hide()
        top_level = true
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if _warning == null:
            _prepare()
        _ink = _shared_material.duplicate()
        material_override = _ink

    func _enter_tree() -> void:
        _leaving = false

    func _exit_tree() -> void:
        _leaving = true
        clear()

    func set_warning(start: Vector3, axis: Vector3, length: float, half_width: float, duration: float = 0.0) -> void:
        if _leaving or not is_inside_tree() or is_queued_for_deletion():
            return
        if not _ok(start, axis, length, half_width):
            clear()
            return
        var frame := _frame(start, axis, half_width, length, WATER_GAP)
        if visible and mesh == _warning and global_transform == frame:
            return
        _cancel_tween()
        mesh = _warning
        global_transform = frame
        _set_crest(false)
        _set_travel(0.0)
        if is_finite(duration) and duration > 0.0:
            _animation = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
            _animation.tween_method(_set_travel, 0.0, 1.0, duration)
            _animation.finished.connect(_finish_warning, CONNECT_ONE_SHOT)
        # Um visibility_changed pode cancelar a preparação no mesmo frame.
        show()

    func set_crest(center: Vector3, axis: Vector3, half_width: float, half_depth: float, progress: float) -> void:
        if _leaving or not is_inside_tree() or is_queued_for_deletion():
            return
        if not _ok(center, axis, half_width, half_depth) or not is_finite(progress):
            clear()
            return
        _cancel_tween()
        if mesh != _crest:
            mesh = _crest
        global_transform = _frame(center, axis, half_width, half_depth, WATER_GAP)
        _set_crest(true)
        _set_travel(clampf(progress, 0.0, 1.0))
        show()

    func clear() -> void:
        _cancel_tween()
        _set_travel(0.0)
        _set_crest(false)
        hide()

    func _cancel_tween() -> void:
        if _animation != null:
            _animation.kill()
            _animation = null

    func _finish_warning() -> void:
        _animation = null

    func _set_travel(value: float) -> void:
        _ink.set_shader_parameter("travel", value)

    func _set_crest(value: bool) -> void:
        if _is_crest != value:
            _is_crest = value
            _ink.set_shader_parameter("crest", value)

    static func _ok(at: Vector3, heading: Vector3, width: float, length: float) -> bool:
        return at.is_finite() and heading.is_finite() and not Vector2(heading.x, heading.z).is_zero_approx() \
            and is_finite(width) and is_finite(length) and width > 0.0 and length > 0.0

    static func _frame(at: Vector3, heading: Vector3, width: float, length: float, above: float) -> Transform3D:
        var axis := Vector3(heading.x, 0.0, heading.z).normalized()
        var side := Vector3(axis.z, 0.0, -axis.x)
        return Transform3D(Basis(side * width, Vector3.UP, axis * length), at + Vector3.UP * above)

    static func _prepare() -> void:
        var shader := Shader.new()
        shader.code = PROGRAM
        _shared_material = ShaderMaterial.new()
        _shared_material.resource_name = "Barão | traço da corrente e espuma"
        _shared_material.shader = shader
        _shared_material.set_shader_parameter("crest", false)
        _shared_material.set_shader_parameter("travel", 0.0)
        _shared_material.set_shader_parameter("arrow_shift", CHEVRON_TRAVEL)
        _shared_material.set_shader_parameter("deep_ink", SHADE)
        _shared_material.set_shader_parameter("shoal_ink", SHOAL)
        _shared_material.set_shader_parameter("foam_ink", FOAM)
        var s := _surface()
        # Trilhos e travessas definem a faixa, com água livre entre os sinais.
        _rect(s, -1.0, -0.83, 0.0, 1.0)
        _rect(s, 0.83, 1.0, 0.0, 1.0)
        _rect(s, -0.83, 0.83, 0.0, 0.023)
        _rect(s, -0.83, 0.83, 0.977, 1.0)
        for i in 4:
            _arrow(s, 0.13 + i * 0.20)
        s.index()
        _warning = s.commit()

        s = _surface()
        # Crista facetada: sobe de trás para frente e se desfaz no próprio retângulo.
        _bands(s, -1.0, -0.24, 0.0, 0.063, 0.68)
        _bands(s, -0.24, 0.35, 0.063, 0.110, 1.00)
        _bands(s, 0.35, 1.0, 0.110, 0.0, 0.78)
        s.index()
        _crest = s.commit()

    static func _surface() -> SurfaceTool:
        var s := SurfaceTool.new()
        s.begin(Mesh.PRIMITIVE_TRIANGLES)
        s.set_material(_shared_material)
        return s

    static func _rect(s: SurfaceTool, left: float, right: float, start: float, end: float) -> void:
        _quad(s, Vector3(left, 0.0, start), Vector3(right, 0.0, start),
            Vector3(right, 0.0, end), Vector3(left, 0.0, end), 1.0)

    static func _arrow(s: SurfaceTool, z: float) -> void:
        var a := Vector3(-0.47, 0.002, z)
        var mid := Vector3(0.0, 0.002, z + 0.069)
        var b := Vector3(0.47, 0.002, z)
        var off := Vector3(0.0, 0.0, 0.031)
        _quad(s, a, mid, mid + off, a + off, 1.0, 1.0)
        _quad(s, mid, b, b + off, mid + off, 1.0, 1.0)

    static func _bands(s: SurfaceTool, start: float, end: float, y_from: float, y_to: float, value: float) -> void:
        _quad(s, Vector3(-1.0, y_from, start), Vector3(1.0, y_from, start),
            Vector3(1.0, y_to, end), Vector3(-1.0, y_to, end), value)

    static func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, value: float, arrow: float = 0.0) -> void:
        s.set_color(Color(value, value, value))
        s.set_uv(Vector2(arrow, 0.0))
        s.add_vertex(a)
        s.add_vertex(b)
        s.add_vertex(c)
        s.add_vertex(a)
        s.add_vertex(c)
        s.add_vertex(d)
