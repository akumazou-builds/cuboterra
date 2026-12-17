extends Node3D
## Mosaico opaco de frisos escuros e placas facetadas. Base Y=0, frente -Z.

signal fall_finished

const LEAD := Color("#39344e")
const LEAD_LIGHT := Color("#65577a")
const BLUE := Color("#587bc6")
const AQUA := Color("#6ac0c2")
const PLUM := Color("#9261b2")
const ROSE := Color("#c27295")
const GOLD := Color("#f2c995")
const IVORY := Color("#f5e6c7")
const BODY_REST := Vector3(0.0, 0.81, 0.0)
const FALL_SECONDS := 0.70

static var _meshes: Array[ArrayMesh] = []
var _body: MeshInstance3D
var _crown: MeshInstance3D
var _lens: MeshInstance3D
var _wings: Array[MeshInstance3D] = []
var _idle_time := 0.0
var _recoil := 0.0
var _falling := false
var _settled := false


func _ready() -> void:
    if _meshes.is_empty():
        _build_meshes()
    _part(self, &"Foundation", Vector3.ZERO, 0)
    _body = _part(self, &"Mantle", BODY_REST, 1)
    _crown = _part(_body, &"Diadem", Vector3(0.0, 0.81, -0.025), 2)
    _lens = _part(_body, &"Lens", Vector3(0.0, 0.38, -0.335), 3)
    for i in 2:
        var side := float(i) * 2.0 - 1.0
        var wing := _part(_body, &"LeftWing" if i == 0 else &"RightWing", Vector3(side * 0.47, 0.59, 0.02), 4)
        wing.rotation = _wing_pose(i, 0.0, 0.0)
        _wings.append(wing)
    var actor := get_parent()
    if actor.has_signal("damaged"):
        actor.connect("damaged", damaged)


func damaged(amount: float) -> void:
    if not _falling and amount > 0.0:
        _recoil = maxf(_recoil, lerpf(0.37, 1.0, clampf(amount / 9.0, 0.0, 1.0)))


## idle → windup → refraction → exposed. A queda é finita e respeita a pausa.
func set_pose(delta: float, phase: StringName, progress: float = 0.0) -> void:
    if not is_node_ready() or _falling:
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
    _idle_time = fposmod(_idle_time + 2.2 * dt, TAU)
    var drop := sin(_idle_time) * 0.017
    var lean := sin(_idle_time + 0.23) * 0.013
    var roll := 0.0
    var fold := 0.0
    var flare := 0.0
    var crown_dip := 0.0
    var lens_size := 1.0
    var response := 17.0
    match phase:
        &"windup":
            var coil := smoothstep(0.0, 0.77, p)
            var rattle := smoothstep(0.32, 0.89, p) * sin(p * TAU * 6.0)
            drop += 0.20 * coil
            lean -= 0.17 * coil
            roll += 0.018 * rattle
            fold = 0.83 * coil
            flare = -0.17 * coil + 0.052 * rattle
            crown_dip = 0.19 * coil
            lens_size = 1.0 - 0.34 * coil
        &"refraction":
            var burst := 1.0 - smoothstep(0.12, 1.0, p)
            drop -= 0.035 * burst
            lean += 0.23 * burst
            fold -= 0.27 * burst
            flare = 0.62 * burst
            crown_dip = -0.11 * burst
            lens_size += 0.29 * burst
            response = 30.0
        &"exposed":
            var rest := 1.0 - smoothstep(0.73, 1.0, p)
            drop += 0.16 * rest
            lean += 0.11 * rest
            roll -= 0.12 * rest
            fold -= 0.20 * rest
            flare -= 0.54 * rest
            crown_dip = 0.32 * rest
            lens_size -= 0.13 * rest
    drop += 0.055 * _recoil
    lean -= 0.28 * _recoil
    roll += 0.16 * _recoil
    _recoil *= exp(-21.0 * dt)
    var blend := 1.0 - exp(-response * dt)
    _body.position = _body.position.lerp(BODY_REST + Vector3(0.0, -drop, 0.0), blend)
    _body.rotation = _body.rotation.lerp(Vector3(lean, 0.0, roll), blend)
    _crown.rotation.x = lerpf(_crown.rotation.x, crown_dip, blend)
    _lens.scale = _lens.scale.lerp(Vector3(lens_size, lens_size, 1.0), blend)
    for i in _wings.size():
        _wings[i].rotation = _wings[i].rotation.lerp(_wing_pose(i, fold, flare), blend)


static func _wing_pose(i: int, fold: float, flare: float) -> Vector3:
    # Mesmo ramo Euler durante a pose. A rotação Y espelha a abertura no espaço global.
    var side := float(i) * 2.0 - 1.0
    return Vector3(0.0, (PI if i == 0 else 0.0) + side * fold, flare)


## A suspensão deixa de enviar quadros, portanto desfaz a preparação imediatamente.
func _neutral() -> void:
    _idle_time = 0.0
    _recoil = 0.0
    _body.position = BODY_REST
    _body.rotation = Vector3.ZERO
    _crown.rotation = Vector3.ZERO
    _lens.scale = Vector3.ONE
    for i in _wings.size():
        _wings[i].rotation = _wing_pose(i, 0.0, 0.0)


func _fall() -> void:
    _falling = true
    var fall := create_tween().set_parallel()
    fall.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    fall.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
    fall.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
    fall.tween_property(_body, "position", Vector3(0.04, 0.49, 0.10), 0.62)
    fall.tween_property(_body, "scale", Vector3(0.92, 0.62, 0.90), 0.62)
    fall.tween_property(_body, "rotation", Vector3(0.42, 0.09, -0.28), 0.62)
    fall.tween_property(_lens, "scale", Vector3(0.50, 0.46, 0.75), 0.34)
    fall.tween_property(_crown, "rotation:x", 0.55, 0.49).set_delay(0.06)
    for i in _wings.size():
        fall.tween_property(_wings[i], "rotation", _wing_pose(i, 0.34, -0.77), 0.48).set_delay(i * 0.035)
    fall.tween_callback(_finish_fall).set_delay(FALL_SECONDS)


func _finish_fall() -> void:
    _settled = true
    fall_finished.emit()


static func _part(parent: Node3D, label: StringName, at: Vector3, mesh_idx: int) -> MeshInstance3D:
    var part := MeshInstance3D.new()
    part.name = label
    part.position = at
    part.mesh = _meshes[mesh_idx]
    part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(part)
    return part


static func _build_meshes() -> void:
    var material := StandardMaterial3D.new()
    material.resource_name = "Vitral | mosaico fosco"
    material.vertex_color_use_as_albedo = true
    material.vertex_color_is_srgb = true
    material.roughness = 0.91
    material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    var s := _surface(material)
    for side in [-1.0, 1.0]:
        _box(s, Vector3(side * 0.37, 0.10, -0.02), Vector3(0.40, 0.20, 0.61), LEAD)
        _box(s, Vector3(side * 0.33, 0.28, 0.025), Vector3(0.30, 0.29, 0.44), LEAD_LIGHT)
        _box(s, Vector3(side * 0.36, 0.16, -0.30), Vector3(0.27, 0.14, 0.105), AQUA)
    _box(s, Vector3(0.0, 0.49, 0.04), Vector3(0.65, 0.43, 0.56), LEAD)
    _box(s, Vector3(0.0, 0.44, 0.32), Vector3(0.46, 0.14, 0.10), BLUE)
    _cache(s)

    s = _surface(material)
    _pane(s, Vector3(0.0, 0.37, 0.0), Vector2(0.63, 0.55), 0.32, 0.21, LEAD)
    _pane(s, Vector3(0.0, 0.22, -0.23), Vector2(0.23, 0.31), 0.10, 0.09, BLUE)
    _pane(s, Vector3(-0.31, 0.43, -0.24), Vector2(0.23, 0.33), 0.085, 0.11, AQUA)
    _pane(s, Vector3(0.31, 0.43, -0.24), Vector2(0.23, 0.33), 0.085, 0.11, ROSE)
    _pane(s, Vector3(0.0, 0.38, 0.295), Vector2(0.37, 0.37), 0.073, 0.12, PLUM)
    _cache(s)

    s = _surface(material)
    _pane(s, Vector3(0.0, 0.20, 0.0), Vector2(0.36, 0.27), 0.20, 0.105, LEAD)
    _pane(s, Vector3(0.0, 0.42, 0.0), Vector2(0.14, 0.16), 0.13, 0.078, GOLD)
    for side in [-1.0, 1.0]:
        _pane(s, Vector3(side * 0.26, 0.32, -0.052), Vector2(0.12, 0.16), 0.11, 0.06, PLUM)
        _box(s, Vector3(side * 0.15, 0.19, -0.185), Vector3(0.13, 0.075, 0.065), IVORY)
    _box(s, Vector3(0.0, 0.104, -0.184), Vector3(0.165, 0.032, 0.053), GOLD)
    _cache(s)

    s = _surface(material)
    _pane(s, Vector3.ZERO, Vector2(0.23, 0.22), 0.065, 0.105, LEAD_LIGHT)
    _pane(s, Vector3(0.0, 0.012, -0.051), Vector2(0.147, 0.147), 0.061, 0.064, GOLD)
    _box(s, Vector3(0.0, 0.024, -0.116), Vector3(0.088, 0.088, 0.024), IVORY)
    _cache(s)

    s = _surface(material)
    # Frisos dos dois lados permitem compartilhar a mesma malha nas duas placas laterais.
    _pane(s, Vector3(0.27, 0.045, 0.0), Vector2(0.23, 0.32), 0.11, 0.105, LEAD)
    _pane(s, Vector3(0.26, 0.135, -0.098), Vector2(0.135, 0.137), 0.032, 0.057, BLUE)
    _pane(s, Vector3(0.26, -0.12, -0.098), Vector2(0.125, 0.104), 0.032, 0.042, ROSE)
    _pane(s, Vector3(0.26, 0.02, 0.098), Vector2(0.147, 0.228), 0.035, 0.074, AQUA)
    _box(s, Vector3(0.47, 0.05, 0.0), Vector3(0.103, 0.14, 0.218), GOLD)
    _cache(s)


static func _surface(material: StandardMaterial3D) -> SurfaceTool:
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    s.set_material(material)
    return s


static func _cache(s: SurfaceTool) -> void:
    s.index()
    _meshes.append(s.commit())


static func _box(s: SurfaceTool, center: Vector3, size: Vector3, tint: Color) -> void:
    var box := BoxMesh.new()
    box.size = size
    var arrays := box.get_mesh_arrays()
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    s.set_color(tint)
    for i in order:
        s.set_normal(normals[i])
        s.add_vertex(center + vertices[i])


## Peça octogonal com faces pigmentadas, não um shader de vidro transparente.
static func _pane(s: SurfaceTool, center: Vector3, half: Vector2, depth: float, bevel: float, tint: Color) -> void:
    var x := half.x
    var y := half.y
    var b := minf(minf(x, y) * 0.92, bevel)
    var outline := PackedVector2Array([
        Vector2(-x + b, y), Vector2(x - b, y), Vector2(x, y - b), Vector2(x, -y + b),
        Vector2(x - b, -y), Vector2(-x + b, -y), Vector2(-x, -y + b), Vector2(-x, y - b),
    ])
    var front := center + Vector3(0.0, 0.0, -depth * 1.13)
    var back := center + Vector3(0.0, 0.0, depth * 1.13)
    for i in 8:
        var a := outline[i]
        var c := outline[(i + 1) & 7]
        var ap := center + Vector3(a.x, a.y, -depth * 0.62)
        var cp := center + Vector3(c.x, c.y, -depth * 0.62)
        var an := center + Vector3(a.x, a.y, depth * 0.62)
        var cn := center + Vector3(c.x, c.y, depth * 0.62)
        var shade := tint.lightened(0.17) if i == 0 or i == 7 else tint.darkened(0.16 if i < 5 else 0.05)
        _tri(s, front, cp, ap, shade)
        _tri(s, back, an, cn, shade.darkened(0.11))
        _tri(s, ap, cp, cn, tint.darkened(0.25))
        _tri(s, ap, cn, an, tint.darkened(0.25))


static func _tri(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
    s.set_color(tint)
    s.set_normal((c - a).cross(b - a).normalized())
    s.add_vertex(a)
    s.add_vertex(b)
    s.add_vertex(c)


## Possuído pelo controlador, que passa as mesmas semi-medidas da zona de dano.
## Uma única malha, sem física, transparência ou lógica por quadro.
class CrossVisual extends MeshInstance3D:
    const ABOVE_FLOOR := 0.024
    static var _warning: StandardMaterial3D
    static var _impact: StandardMaterial3D
    static var _last_shape := Vector2.ZERO
    static var _shared_cross: ArrayMesh
    var _shape := Vector2.ZERO

    func _init() -> void:
        hide()
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        # As faixas seguem os eixos mundiais mesmo em um controlador transformado.
        top_level = true
        if _warning == null:
            _warning = _material(Color("#efad62"), "Vitral | aviso")
            _impact = _material(Color("#ffe3b8"), "Vitral | refração")

    func set_cross(center: Vector3, half_length: float, half_width: float, phase: StringName, _progress: float = 0.0) -> void:
        if (phase != &"windup" and phase != &"refraction") or not center.is_finite() \
                or not is_finite(half_length) or not is_finite(half_width) \
                or half_length <= 0.0 or half_width <= 0.0 or half_width > half_length:
            hide()
            return
        var next := Vector2(half_length, half_width)
        if _shape != next:
            _shape = next
            if _shared_cross == null or _last_shape != next:
                _last_shape = next
                _shared_cross = _make_cross(half_length, half_width)
            mesh = _shared_cross
        global_transform = Transform3D(Basis.IDENTITY, center + Vector3(0.0, ABOVE_FLOOR, 0.0))
        material_override = _impact if phase == &"refraction" else _warning
        show()

    static func _material(tint: Color, label: String) -> StandardMaterial3D:
        var mat := StandardMaterial3D.new()
        mat.resource_name = label
        mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
        mat.cull_mode = BaseMaterial3D.CULL_DISABLED
        mat.vertex_color_use_as_albedo = true
        mat.vertex_color_is_srgb = true
        mat.albedo_color = tint
        return mat

    static func _make_cross(l: float, w: float) -> ArrayMesh:
        var s := SurfaceTool.new()
        s.begin(Mesh.PRIMITIVE_TRIANGLES)
        var end := l - w
        var trim := minf(w * 0.26, 0.11)
        # O centro só tem um piso: brilho formado por frisos, sem somar alfa.
        _stripe(s, -w, w, -w, w, 0, Color(0.29, 0.24, 0.32))
        _stripe(s, -trim, trim, -w, w, 0, Color(0.91, 0.91, 0.91), 0.001)
        _stripe(s, -w, -trim, -trim, trim, 0, Color(0.91, 0.91, 0.91), 0.001)
        _stripe(s, trim, w, -trim, trim, 0, Color(0.91, 0.91, 0.91), 0.001)
        if end > 0.0:
            var cap := minf(trim, end * 0.32)
            for dir in 4:
                _stripe(s, -w, w, w, l, dir, Color(0.40, 0.36, 0.42))
                _stripe(s, -w, -w + trim, w, l - cap, dir, Color.WHITE, 0.001)
                _stripe(s, w - trim, w, w, l - cap, dir, Color.WHITE, 0.001)
                _stripe(s, -w, w, l - cap, l, dir, Color.WHITE, 0.001)
                for j in 3:
                    var at := w + end * (0.20 + 0.20 * float(j))
                    _stripe(s, -w * 0.43, w * 0.43, at, at + cap * 0.65, dir, Color(0.84, 0.84, 0.84), 0.001)
        s.index()
        return s.commit()

    static func _stripe(s: SurfaceTool, x1: float, x2: float, z1: float, z2: float, arm: int, tint: Color, y: float = 0.0) -> void:
        s.set_color(tint)
        var a := _turn(x1, y, z1, arm)
        var b := _turn(x2, y, z1, arm)
        var c := _turn(x2, y, z2, arm)
        var d := _turn(x1, y, z2, arm)
        s.add_vertex(a)
        s.add_vertex(b)
        s.add_vertex(c)
        s.add_vertex(a)
        s.add_vertex(c)
        s.add_vertex(d)

    static func _turn(x: float, y: float, z: float, arm: int) -> Vector3:
        match arm:
            1: return Vector3(z, y, -x)
            2: return Vector3(-x, y, -z)
            3: return Vector3(-z, y, x)
        return Vector3(x, y, z)
