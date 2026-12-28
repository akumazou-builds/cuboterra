extends Node3D
## Mosaico opaco de frisos escuros e placas facetadas. Base Y=0, frente -Z.

signal fall_finished

const BossSurface = preload("res://scripts/entities/boss_surface.gd")
const LEAD := Color("#39344e")
const LEAD_LIGHT := Color("#65577a")
const BLUE := Color("#587bc6")
const AQUA := Color("#6ac0c2")
const PLUM := Color("#9261b2")
const ROSE := Color("#c27295")
const GOLD := Color("#f2c995")
const IVORY := Color("#f5e6c7")
const GLASS_LIGHT := Color("#cff4ef")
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
    var sculpt := preload("res://scripts/entities/cave_sculpt.gd").new()
    sculpt.vitral()
    _meshes = sculpt.parts


class CrossVisual extends MeshInstance3D:
    const ABOVE_FLOOR := 0.024
    const EDGE_PIGMENT := Color("#f8e2b1")
    const FLOOR_PIGMENT := Color("#3b2c42")
    const DETAIL_PIGMENT := Color("#cdae78")
    const PROGRAM := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float half_length = 4.0;
uniform float half_width = 0.72;
uniform float warning_progress = 0.0;
uniform bool refraction = false;
uniform vec4 edge_ink : source_color;
uniform vec4 floor_ink : source_color;
uniform vec4 detail_ink : source_color;
varying vec2 cross_xz;

void vertex() {
    cross_xz = VERTEX.xz;
}

void fragment() {
    vec2 p = abs(cross_xz);
    float major = max(p.x, p.y);
    float minor = min(p.x, p.y);
    float trim = min(half_width * 0.26, 0.11);
    float from_edge = min(half_length - major, half_width - minor);
    if (major < half_width) {
        from_edge = min(half_length - major, length(vec2(half_width) - p));
    }
    float edge = 1.0 - smoothstep(trim * 0.65, trim, from_edge);

    float into_arm = clamp((major - half_width) / max(half_length - half_width, 0.01), 0.0, 1.0);
    float across_arm = clamp(minor / half_width, 0.0, 1.0);
    float spine = 1.0 - smoothstep(0.49, 0.65, across_arm);
    float center_cell = 1.0 - smoothstep(0.92, 1.06, major / half_width);
    float diamond = (p.x + p.y) / half_width;

    float detail = 0.0;
    if (refraction) {
        // Barras largas entrecortadas e núcleo em losango duplo, sem piscar.
        float ribs = 1.0 - smoothstep(0.16, 0.26, abs(fract(into_arm * 5.0 + 0.42) - 0.5));
        float gaps = smoothstep(0.13, 0.22, across_arm);
        float facets = 1.0 - smoothstep(0.09, 0.16, abs(diamond - 0.55));
        float core = 1.0 - smoothstep(0.31, 0.41, diamond);
        detail = mix(ribs * gaps * spine, max(facets, core), center_cell);
    } else {
        // Padrão fixo de setas para dentro. A frente de progresso desliza de 1 a 0.
        float arrows = 1.0 - smoothstep(0.11, 0.23, abs(fract(into_arm * 4.0 - across_arm * 0.43 + 0.31) - 0.5));
        float front = 1.0 - warning_progress;
        float passing = 1.0 - smoothstep(0.085, 0.23, abs(into_arm - front));
        float inlay = 1.0 - smoothstep(0.04, 0.13, abs(diamond - 0.48));
        detail = mix(arrows * spine * (0.40 + passing * 0.56), inlay * (0.42 + warning_progress * 0.40), center_cell);
    }
    vec3 ink = mix(floor_ink.rgb, detail_ink.rgb, detail);
    ALBEDO = mix(ink, edge_ink.rgb, edge);
}
"""
    static var _program: Shader
    static var _last_shape := Vector2.ZERO
    static var _shared_cross: ArrayMesh
    var _warning: ShaderMaterial
    var _impact: ShaderMaterial
    var _shape := Vector2.ZERO
    var _point := Vector3.INF
    var _phase: StringName = &""
    var _animation: Tween

    func _init() -> void:
        hide()
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        top_level = true
        if _program == null:
            _program = Shader.new()
            _program.code = PROGRAM
        _warning = _paint(false)
        _impact = _paint(true)

    func set_cross(center: Vector3, half_length: float, half_width: float, phase: StringName,
            progress: float = 0.0, seconds: float = 0.0) -> void:
        if (phase != &"windup" and phase != &"refraction") or not center.is_finite() \
                or not is_finite(half_length) or not is_finite(half_width) or not is_finite(progress) or not is_finite(seconds) \
                or half_length <= 0.0 or half_width <= 0.0 or half_width > half_length:
            clear_cross()
            return
        var next := Vector2(half_length, half_width)
        # Um segundo sinal igual durante a mesma preparação não reinicia o relógio.
        if phase == &"windup" and _phase == phase and visible and center == _point and next == _shape \
                and seconds > 0.0 and _animation != null and _animation.is_running():
            return
        _stop_timing()
        if _shape != next:
            _shape = next
            if _shared_cross == null or _last_shape != next:
                _last_shape = next
                _shared_cross = _make_cross(half_length, half_width)
            mesh = _shared_cross
            for mat in [_warning, _impact]:
                mat.set_shader_parameter("half_length", half_length)
                mat.set_shader_parameter("half_width", half_width)
        _point = center
        _phase = phase
        global_transform = Transform3D(Basis.IDENTITY, center + Vector3(0.0, ABOVE_FLOOR, 0.0))
        material_override = _impact if phase == &"refraction" else _warning
        if phase == &"windup":
            var p := clampf(progress, 0.0, 1.0)
            _display_progress(p)
            if seconds > 0.0 and p < 1.0 and is_inside_tree():
                _animation = create_tween()
                _animation.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
                _animation.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
                _animation.tween_method(_display_progress, p, 1.0, seconds * (1.0 - p))
                _animation.tween_callback(_end_timing)
        # visibility_changed pode esconder ou remover o dono de forma síncrona.
        # Neste ponto o Tween já existe e não há passos pendentes após o sinal.
        show()

    func _exit_tree() -> void:
        _stop_timing()

    func clear_cross() -> void:
        _stop_timing()
        _phase = &""
        hide()

    func _stop_timing() -> void:
        if _animation != null:
            _animation.kill()
            _animation = null

    func _end_timing() -> void:
        _animation = null

    func _display_progress(value: float) -> void:
        _warning.set_shader_parameter("warning_progress", value)

    static func _paint(impact: bool) -> ShaderMaterial:
        var mat := ShaderMaterial.new()
        mat.resource_name = "Vitral | ranhuras de refração" if impact else "Vitral | setas de aviso"
        mat.shader = _program
        mat.set_shader_parameter("refraction", impact)
        mat.set_shader_parameter("warning_progress", 1.0 if impact else 0.0)
        mat.set_shader_parameter("edge_ink", EDGE_PIGMENT)
        mat.set_shader_parameter("floor_ink", FLOOR_PIGMENT)
        mat.set_shader_parameter("detail_ink", DETAIL_PIGMENT)
        return mat

    static func _make_cross(l: float, w: float) -> ArrayMesh:
        var s := SurfaceTool.new()
        s.begin(Mesh.PRIMITIVE_TRIANGLES)
        _quad(s, -w, w, -w, w, 0)
        if l > w:
            for side in 4:
                _quad(s, -w, w, w, l, side)
        s.index()
        return s.commit()

    static func _quad(s: SurfaceTool, x1: float, x2: float, z1: float, z2: float, arm: int) -> void:
        var a := _turn(x1, z1, arm)
        var b := _turn(x2, z1, arm)
        var c := _turn(x2, z2, arm)
        var d := _turn(x1, z2, arm)
        s.add_vertex(a)
        s.add_vertex(b)
        s.add_vertex(c)
        s.add_vertex(a)
        s.add_vertex(c)
        s.add_vertex(d)

    static func _turn(x: float, z: float, arm: int) -> Vector3:
        match arm:
            1: return Vector3(z, 0.0, -x)
            2: return Vector3(-x, 0.0, -z)
            3: return Vector3(-z, 0.0, x)
        return Vector3(x, 0.0, z)
