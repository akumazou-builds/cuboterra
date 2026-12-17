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
        _box(s, Vector3(0.107 + k * 0.179, 0.42 + 0.014 * (2 - k), 0.018),
                Vector3(0.177, 0.80 - 0.036 * k, 0.14), color)
    for y in [0.20, 0.64]:
        _box(s, Vector3(0.27, y, -0.057), Vector3(0.51, 0.075, 0.068), PATINA)
        _box(s, Vector3(0.093, y, -0.096), Vector3(0.105, 0.108, 0.035), COPPER)
        _box(s, Vector3(0.476, y, -0.096), Vector3(0.040, 0.043, 0.036), BRASS)
    _box(s, Vector3(0.508, 0.411, -0.073), Vector3(0.076, 0.17, 0.09), COPPER)
    _cache(s)


static func _surface(mat: StandardMaterial3D) -> SurfaceTool:
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    s.set_material(mat)
    return s


static func _cache(s: SurfaceTool) -> void:
    s.index()
    _parts.append(s.commit())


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
    static var _warning: ArrayMesh
    static var _crest: ArrayMesh

    func _init() -> void:
        hide()
        top_level = true
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if _warning == null:
            _prepare()

    func set_warning(start: Vector3, axis: Vector3, length: float, half_width: float, _duration: float = 0.0) -> void:
        if not _ok(start, axis, length, half_width):
            clear()
            return
        mesh = _warning
        global_transform = _frame(start, axis, half_width, length, WATER_GAP)
        show()

    func set_crest(center: Vector3, axis: Vector3, half_width: float, half_depth: float, progress: float) -> void:
        if not _ok(center, axis, half_width, half_depth) or not is_finite(progress):
            clear()
            return
        mesh = _crest
        global_transform = _frame(center, axis, half_width, half_depth, WATER_GAP)
        show()

    func clear() -> void:
        hide()

    static func _ok(at: Vector3, heading: Vector3, width: float, length: float) -> bool:
        return at.is_finite() and heading.is_finite() and not Vector2(heading.x, heading.z).is_zero_approx() \
            and is_finite(width) and is_finite(length) and width > 0.0 and length > 0.0

    static func _frame(at: Vector3, heading: Vector3, width: float, length: float, above: float) -> Transform3D:
        var axis := Vector3(heading.x, 0.0, heading.z).normalized()
        var side := Vector3(axis.z, 0.0, -axis.x)
        return Transform3D(Basis(side * width, Vector3.UP, axis * length), at + Vector3.UP * above)

    static func _prepare() -> void:
        var mat := StandardMaterial3D.new()
        mat.resource_name = "Barão | tinta de espuma"
        mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        mat.vertex_color_use_as_albedo = true
        mat.vertex_color_is_srgb = true
        var s := _surface(mat)
        var dim := Color("#487f77")
        var stripe := Color("#b4d8b9")
        # Trilhos e travessas deixam a água visível. As bordas coincidem com a faixa.
        _rect(s, -1.0, -0.83, 0.0, 1.0, 0.0, dim)
        _rect(s, 0.83, 1.0, 0.0, 1.0, 0.0, dim)
        _rect(s, -0.83, 0.83, 0.0, 0.023, 0.0, stripe)
        _rect(s, -0.83, 0.83, 0.976, 1.0, 0.0, stripe)
        for i in range(1, 5):
            var z := i * 0.196
            _arrow(s, z, stripe)
        s.index()
        _warning = s.commit()

        s = _surface(mat)
        var cool := Color("#659d9e")
        var foam := Color("#d3efd8")
        # Uma crista baixa com faces facetadas. X e Z unitários são a caixa do golpe.
        _bands(s, -1.0, -0.24, 0.0, 0.085, cool)
        _bands(s, -0.24, 0.35, 0.085, 0.100, foam)
        _bands(s, 0.35, 1.0, 0.100, 0.0, Color("#89bfbc"))
        s.index()
        _crest = s.commit()

    static func _surface(mat: StandardMaterial3D) -> SurfaceTool:
        var s := SurfaceTool.new()
        s.begin(Mesh.PRIMITIVE_TRIANGLES)
        s.set_material(mat)
        return s

    static func _rect(s: SurfaceTool, left: float, right: float, start: float, end: float, y: float, tint: Color) -> void:
        _quad(s, Vector3(left, y, start), Vector3(right, y, start),
            Vector3(right, y, end), Vector3(left, y, end), tint)

    static func _arrow(s: SurfaceTool, z: float, tint: Color) -> void:
        var a := Vector3(-0.47, 0.002, z)
        var mid := Vector3(0.0, 0.002, z + 0.069)
        var b := Vector3(0.47, 0.002, z)
        var off := Vector3(0.0, 0.0, 0.031)
        _quad(s, a, mid, mid + off, a + off, tint)
        _quad(s, mid, b, b + off, mid + off, tint)

    static func _bands(s: SurfaceTool, start: float, end: float, y_from: float, y_to: float, tint: Color) -> void:
        _quad(s, Vector3(-1.0, y_from, start), Vector3(1.0, y_from, start),
            Vector3(1.0, y_to, end), Vector3(-1.0, y_to, end), tint)

    static func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
        s.set_color(tint)
        s.add_vertex(a)
        s.add_vertex(b)
        s.add_vertex(c)
        s.add_vertex(a)
        s.add_vertex(c)
        s.add_vertex(d)
