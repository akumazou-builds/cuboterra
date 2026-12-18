extends Node3D
## Salamandra de carvão e placas rubras. Quatro patas, mandíbula e cauda articulada.
## A cavidade âmbar é pigmento; o encontro é o único relógio da pose ativa.
signal fall_finished

const COAL := Color("#38333b")
const COAL_LIGHT := Color("#56464a")
const SOOT := Color("#2a242c")
const CLAY := Color("#79443f")
const RUBY := Color("#a45345")
const RUBY_LIGHT := Color("#c87353")
const CINDER := Color("#634b49")
const GLAZE := Color("#a5684e")
const AMBER := Color("#dda362")
const AMBER_EDGE := Color("#edc591")
const BODY_HOME := Vector3(0.0, 0.51, 0.09)
const FALL_SECONDS := 0.73

static var _parts: Array[ArrayMesh] = []
var _body: MeshInstance3D
var _head: MeshInstance3D
var _jaw: MeshInstance3D
var _tail: MeshInstance3D
var _tail_tip: MeshInstance3D
var _crests: Array[MeshInstance3D] = []
var _clock := 0.0
var _kick := 0.0
var _falling := false


func _ready() -> void:
    if _parts.is_empty():
        _build()
    for z in [-0.43, 0.44]:
        for x in [-0.43, 0.43]:
            var label := "Fore" if z < 0 else "Hind"
            label += "Left" if x < 0 else "Right"
            _part(self, StringName(label), Vector3(x, 0.0, z), 0)
    _body = _part(self, &"Carapace", BODY_HOME, 1)
    _head = _part(_body, &"Snout", Vector3(0.0, 0.14, -0.54), 2)
    _jaw = _part(_head, &"Jaw", Vector3(0.0, -0.11, -0.11), 3)
    _tail = _part(_body, &"TailBase", Vector3(0.0, 0.09, 0.48), 4)
    _tail_tip = _part(_tail, &"TailTip", Vector3(0.02, 0.0, 0.55), 5)
    for i in 2:
        var side := float(i * 2 - 1)
        var crest := _part(_body, &"LeftCrest" if i == 0 else &"RightCrest", Vector3(side * 0.28, 0.42, -0.018), 6)
        crest.scale.x = -side
        _crests.append(crest)
    _neutral()
    var actor := get_parent()
    if actor.has_signal("damaged"):
        actor.connect("damaged", damaged)


func damaged(amount: float) -> void:
    if not _falling and amount > 0.0:
        _kick = maxf(_kick, lerpf(0.37, 1.0, clampf(amount / 9.0, 0.0, 1.0)))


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
    _clock = fposmod(_clock + 2.05 * dt, TAU)
    var dip := sin(_clock) * 0.015
    var advance := 0.0
    var lean := sin(_clock + 0.55) * 0.018
    var nod := 0.02
    var jaw := -0.065
    var tail_yaw := sin(_clock * 0.5) * 0.095
    var tail_lift := 0.025
    var tip := 0.10
    var fan := 0.18
    var tremor := 0.0
    var speed := 18.0
    match phase:
        &"windup":
            var squeeze := smoothstep(0.02, 0.84, p)
            tremor = smoothstep(0.47, 0.90, p) * sin(p * TAU * 6.0)
            dip += 0.072 * squeeze
            advance = 0.11 * squeeze
            lean -= 0.14 * squeeze
            nod = 0.11 * squeeze
            jaw += 0.039 * squeeze
            tail_lift = -0.30 * squeeze
            tail_yaw += 0.38 * squeeze
            tip += 0.32 * squeeze
            fan -= 0.165 * squeeze
        &"sweep":
            var breath := 1.0 - smoothstep(0.69, 1.0, p) * 0.44
            advance = -0.105 * breath
            lean += 0.10 * breath
            nod = -0.10 * breath
            jaw = -0.51 * breath
            tail_lift = 0.135 * breath
            tail_yaw -= 0.19 * breath
            tip = -0.29 * breath
            fan = 0.55 * breath
            speed = 29.0
        &"exposed":
            var rest := 1.0 - smoothstep(0.76, 1.0, p)
            dip += 0.105 * rest
            lean += 0.045 * rest
            nod = -0.10 * rest
            jaw = -0.30 * rest
            tail_lift = 0.08 * rest
            tip = 0.14 * rest
            fan += 0.74 * rest
    lean -= _kick * 0.20
    nod += _kick * 0.14
    _kick *= exp(-22.0 * dt)
    var t := 1.0 - exp(-speed * dt)
    _body.position = _body.position.lerp(BODY_HOME + Vector3(0.0, -dip, advance), t)
    _body.rotation.x = lerpf(_body.rotation.x, lean, t)
    _head.rotation.x = lerpf(_head.rotation.x, nod, t)
    _jaw.rotation.x = lerpf(_jaw.rotation.x, jaw, t)
    _tail.rotation = _tail.rotation.lerp(Vector3(tail_lift, tail_yaw, tremor * 0.042), t)
    _tail_tip.rotation = _tail_tip.rotation.lerp(Vector3(tail_lift * 0.68, tip, 0.0), t)
    for i in 2:
        var side := float(i * 2 - 1)
        _crests[i].rotation.z = lerpf(_crests[i].rotation.z, -side * (fan + 0.035 * tremor), t)


func _neutral() -> void:
    _clock = 0.0
    _kick = 0.0
    _body.position = BODY_HOME
    _body.rotation = Vector3.ZERO
    _head.rotation = Vector3(0.02, 0.0, 0.0)
    _jaw.rotation = Vector3(-0.065, 0.0, 0.0)
    _tail.rotation = Vector3(0.025, 0.0, 0.0)
    _tail_tip.rotation = Vector3(0.017, 0.10, 0.0)
    _crests[0].rotation = Vector3(0.0, 0.0, 0.18)
    _crests[1].rotation = Vector3(0.0, 0.0, -0.18)


func _fall() -> void:
    _falling = true
    var f := create_tween().set_parallel()
    f.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    f.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
    f.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
    f.tween_property(_body, "position", Vector3(0.025, 0.38, 0.11), 0.61)
    f.tween_property(_body, "rotation", Vector3(-0.08, 0.055, -0.14), 0.61)
    f.tween_property(_body, "scale", Vector3(0.97, 0.79, 0.97), 0.61)
    f.tween_property(_head, "rotation:x", -0.13, 0.44).set_delay(0.11)
    f.tween_property(_jaw, "rotation:x", -0.15, 0.44).set_delay(0.04)
    f.tween_property(_tail, "rotation", Vector3(0.11, 0.42, -0.07), 0.51).set_delay(0.06)
    f.tween_property(_tail_tip, "rotation", Vector3(0.021, 0.57, -0.052), 0.51).set_delay(0.13)
    for i in 2:
        var side := float(i * 2 - 1)
        f.tween_property(_crests[i], "rotation:z", -0.31 * side, 0.42).set_delay(0.07 * i)
    f.tween_callback(fall_finished.emit).set_delay(FALL_SECONDS)


static func _part(parent: Node3D, label: StringName, at: Vector3, index: int) -> MeshInstance3D:
    var m := MeshInstance3D.new()
    m.name = label
    m.position = at
    m.mesh = _parts[index]
    m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(m)
    return m


static func _build() -> void:
    var mat := StandardMaterial3D.new()
    mat.resource_name = "Ardelume | carvão e placas rubras"
    mat.vertex_color_use_as_albedo = true
    mat.vertex_color_is_srgb = true
    mat.roughness = 0.96
    mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    var s := _surface(mat)
    _box(s, Vector3(0.0, 0.095, 0.0), Vector3(0.31, 0.19, 0.44), SOOT)
    _box(s, Vector3(0.0, 0.25, 0.04), Vector3(0.27, 0.30, 0.31), COAL_LIGHT)
    _box(s, Vector3(0.0, 0.38, 0.045), Vector3(0.30, 0.12, 0.28), CLAY)
    for toe in [-1, 1]:
        _box(s, Vector3(toe * 0.076, 0.072, -0.211 + toe * 0.012), Vector3(0.067, 0.086, 0.119), GLAZE)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.0, 0.10, 0.008), Vector3(0.91, 0.42, 1.02), SOOT)
    _box(s, Vector3(0.0, 0.255, 0.08), Vector3(0.94, 0.34, 0.88), COAL)
    _box(s, Vector3(0.0, 0.14, -0.405), Vector3(0.72, 0.31, 0.36), COAL_LIGHT)
    _box(s, Vector3(0.0, 0.34, -0.026), Vector3(0.59, 0.19, 0.63), CLAY)
    _box(s, Vector3(0.0, 0.433, -0.026), Vector3(0.37, 0.075, 0.48), AMBER)
    _box(s, Vector3(0.0, 0.468, -0.025), Vector3(0.19, 0.022, 0.30), AMBER_EDGE)
    # Escama tostada na base da crista, sem fechar o núcleo âmbar quando exposto.
    _box(s, Vector3(0.041, 0.392, 0.39), Vector3(0.42, 0.093, 0.238), CINDER)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.46, 0.236, 0.286), Vector3(0.15, 0.224, 0.305), GLAZE)
        _box(s, Vector3(side * 0.464, 0.179, -0.329), Vector3(0.152, 0.178, 0.258), RUBY)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.0, 0.09, -0.10), Vector3(0.66, 0.35, 0.42), COAL)
    _box(s, Vector3(0.0, 0.034, -0.36), Vector3(0.60, 0.212, 0.29), SOOT)
    _box(s, Vector3(0.0, 0.17, -0.18), Vector3(0.55, 0.15, 0.38), RUBY)
    _box(s, Vector3(-0.023, 0.255, -0.107), Vector3(0.31, 0.101, 0.23), GLAZE)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.29, 0.136, -0.27), Vector3(0.115, 0.111, 0.18), RUBY_LIGHT)
        _box(s, Vector3(side * 0.322, 0.125, -0.32), Vector3(0.055, 0.053, 0.094), AMBER_EDGE)
        _box(s, Vector3(side * 0.17, 0.090, -0.492), Vector3(0.07, 0.054, 0.048), COAL_LIGHT)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.0, -0.048, -0.195), Vector3(0.543, 0.135, 0.42), COAL_LIGHT)
    _box(s, Vector3(0.0, 0.018, -0.202), Vector3(0.40, 0.04, 0.34), AMBER)
    _box(s, Vector3(0.0, 0.032, -0.285), Vector3(0.257, 0.022, 0.17), AMBER_EDGE)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.218, 0.012, -0.35), Vector3(0.060, 0.075, 0.075), GLAZE)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.0, 0.025, 0.16), Vector3(0.50, 0.31, 0.34), COAL)
    _box(s, Vector3(0.0, 0.015, 0.42), Vector3(0.366, 0.24, 0.37), COAL_LIGHT)
    _box(s, Vector3(-0.023, 0.155, 0.16), Vector3(0.31, 0.14, 0.22), RUBY)
    _box(s, Vector3(0.035, 0.11, 0.44), Vector3(0.25, 0.09, 0.205), GLAZE)
    _cache(s)

    s = _surface(mat)
    _box(s, Vector3(0.0, 0.0, 0.16), Vector3(0.29, 0.20, 0.33), COAL)
    _box(s, Vector3(0.0, 0.01, 0.43), Vector3(0.221, 0.14, 0.27), RUBY)
    _box(s, Vector3(0.0, 0.055, 0.555), Vector3(0.14, 0.11, 0.18), RUBY_LIGHT)
    _box(s, Vector3(-0.017, 0.095, 0.16), Vector3(0.199, 0.087, 0.22), CINDER)
    _cache(s)

    s = _surface(mat)
    # Arestas em escada nas duas metades da crista. Os lados abrem juntos.
    _box(s, Vector3(0.14, 0.013, 0.012), Vector3(0.30, 0.108, 0.72), CINDER)
    _box(s, Vector3(0.159, 0.056, -0.189), Vector3(0.312, 0.114, 0.24), GLAZE)
    _box(s, Vector3(0.162, 0.113, -0.191), Vector3(0.23, 0.116, 0.17), RUBY_LIGHT)
    _box(s, Vector3(0.150, 0.077, 0.056), Vector3(0.303, 0.118, 0.21), RUBY)
    _box(s, Vector3(0.146, 0.125, 0.060), Vector3(0.20, 0.091, 0.137), RUBY_LIGHT)
    _box(s, Vector3(0.112, 0.064, 0.278), Vector3(0.236, 0.105, 0.18), CLAY)
    _cache(s)


static func _surface(mat: StandardMaterial3D) -> SurfaceTool:
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    s.set_material(mat)
    return s


static func _cache(s: SurfaceTool) -> void:
    s.index()
    _parts.append(s.commit())


static func _box(s: SurfaceTool, center: Vector3, size: Vector3, tint: Color) -> void:
    var primitive := BoxMesh.new()
    primitive.size = size
    var array := primitive.get_mesh_arrays()
    var verts: PackedVector3Array = array[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = array[Mesh.ARRAY_NORMAL]
    var indices: PackedInt32Array = array[Mesh.ARRAY_INDEX]
    s.set_color(tint)
    for idx in indices:
        s.set_normal(normals[idx])
        s.add_vertex(center + verts[idx])


## Dois lotes unitários imutáveis: contorno/hachura de cinza e crista facetada.
## O sinal define a geometria. O relógio da preparação só pigmenta o interior.
class FanVisual extends MeshInstance3D:
    const FLOOR_GAP := 0.030
    const STEPS := 32
    const RIM_INK := Color(0.98, 0.81, 0.56)
    const LOW_INK := Color(0.23, 0.097, 0.094)
    const CREST_INK := Color(1.0, 0.89, 0.65)
    const PROGRAM := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float radius_in = 0.0;
uniform float radius_out = 1.0;
uniform float half_angle = 0.65;
uniform float travel = 0.0;
uniform bool crest = false;
uniform vec4 rim_color : source_color;
uniform vec4 dark_color : source_color;
uniform vec4 crest_color : source_color;
varying vec2 ground;

void vertex() {
    float angle = (UV.x * 2.0 - 1.0) * half_angle;
    float radius = mix(radius_in, radius_out, UV.y);
    VERTEX.x = sin(angle) * radius;
    VERTEX.z = cos(angle) * radius;
    ground = VERTEX.xz;
}

void fragment() {
    if (crest) {
        // As cordas entre vértices podem cortar o círculo interno de leve.
        // Trimar pelo raio do dano impede pintura do lado já seguro da onda.
        if (dot(ground, ground) < radius_in * radius_in) {
            discard;
        }
        float tooth = step(0.34, fract(UV.x * 9.0));
        float ridge = step(0.58, UV.y) * (1.0 - step(0.75 + 0.17 * tooth, UV.y));
        vec3 coal = mix(dark_color.rgb, crest_color.rgb, 0.22 + 0.35 * COLOR.r);
        vec3 lip = mix(coal, dark_color.rgb, smoothstep(0.93, 1.0, UV.y) * 0.84);
        ALBEDO = mix(lip, crest_color.rgb, ridge * (0.88 - 0.12 * travel));
    } else {
        // Friso duplo fixo: as duas laterais e o arco terminal não usam travel.
        float width = clamp(radius_out * 0.038, 0.085, 0.22);
        float lateral = min(UV.x, 1.0 - UV.x) * 2.0 * half_angle * length(ground);
        float edge = min(lateral, (1.0 - UV.y) * radius_out) / width;
        if (edge < 1.0) {
            float light_band = step(0.29, edge) * (1.0 - step(0.89, edge));
            ALBEDO = mix(dark_color.rgb, rim_color.rgb, light_band);
        } else {
            // Hachuras espelhadas separam a área em risco do piso visível.
            // A frente de cinza acentua a tinta local; não apaga o aviso.
            float hatch = fract(UV.y * 4.0 + abs(UV.x - 0.5) * 3.2);
            if (hatch >= 0.27) {
                discard;
            }
            float front = 1.0 - smoothstep(0.0, 0.21, abs(UV.y - mix(0.08, 0.92, travel)));
            float strand = smoothstep(0.05, 0.11, hatch);
            ALBEDO = mix(dark_color.rgb, rim_color.rgb, strand * (0.54 + 0.38 * front));
        }
    }
}
"""
    static var _shader: Shader
    static var _shared_material: ShaderMaterial
    static var _warning: ArrayMesh
    static var _sweep: ArrayMesh
    var _ink: ShaderMaterial
    var _bound := 0.0
    var _animation: Tween
    var _is_crest := false
    var _leaving := false

    func _init() -> void:
        hide()
        top_level = true
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if _shader == null:
            _prepare()
        _ink = _shared_material.duplicate()
        material_override = _ink

    func _enter_tree() -> void:
        _leaving = false

    func _exit_tree() -> void:
        _leaving = true
        clear()

    func set_warning(origin: Vector3, axis: Vector3, reach: float, half_angle: float, duration: float = 0.0) -> void:
        if _leaving or not is_inside_tree() or is_queued_for_deletion():
            return
        if not _valid(origin, axis, 0.0, reach, half_angle):
            clear()
            return
        if visible and _animation != null and global_position == origin + Vector3.UP * FLOOR_GAP \
                and global_basis.z == Vector3(axis.x, 0.0, axis.z).normalized() \
                and _ink.get_shader_parameter("radius_out") == reach and _ink.get_shader_parameter("half_angle") == half_angle:
            return
        _cancel_tween()
        _apply(origin, axis, 0.0, reach, half_angle, 0.0, false)
        if is_finite(duration) and duration > 0.0:
            _animation = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
            _animation.tween_method(_set_travel, 0.0, 1.0, duration)
            _animation.finished.connect(_finish_warning, CONNECT_ONE_SHOT)
        # visibility_changed pode cancelar o encontro de forma síncrona.
        show()

    func set_sweep(origin: Vector3, axis: Vector3, inner: float, outer: float, half_angle: float, progress: float) -> void:
        if _leaving or not is_inside_tree() or is_queued_for_deletion():
            return
        if not _valid(origin, axis, inner, outer, half_angle) or not is_finite(progress):
            clear()
            return
        _cancel_tween()
        _apply(origin, axis, inner, outer, half_angle, clampf(progress, 0.0, 1.0), true)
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

    func _apply(origin: Vector3, direction: Vector3, inner: float, outer: float, angle: float, progress: float, is_crest: bool) -> void:
        var axis := Vector3(direction.x, 0.0, direction.z).normalized()
        var side := Vector3(axis.z, 0.0, -axis.x)
        global_transform = Transform3D(Basis(side, Vector3.UP, axis), origin + Vector3.UP * FLOOR_GAP)
        var view := _sweep if is_crest else _warning
        if mesh != view:
            mesh = view
        _ink.set_shader_parameter("radius_in", inner)
        _ink.set_shader_parameter("radius_out", outer)
        _ink.set_shader_parameter("half_angle", angle)
        _set_travel(progress)
        _set_crest(is_crest)
        if outer > _bound:
            _bound = outer
            custom_aabb = AABB(Vector3(-_bound, 0.0, -_bound), Vector3(2.0 * _bound, 0.18, 2.0 * _bound))

    static func _valid(at: Vector3, direction: Vector3, inner: float, outer: float, angle: float) -> bool:
        return at.is_finite() and direction.is_finite() and not Vector2(direction.x, direction.z).is_zero_approx() \
            and is_finite(inner) and is_finite(outer) and is_finite(angle) and inner >= 0.0 and outer > inner \
            and angle > 0.0 and angle <= PI

    static func _prepare() -> void:
        _shader = Shader.new()
        _shader.code = PROGRAM
        _shared_material = ShaderMaterial.new()
        _shared_material.shader = _shader
        _shared_material.set_shader_parameter("crest", false)
        _shared_material.set_shader_parameter("rim_color", RIM_INK)
        _shared_material.set_shader_parameter("dark_color", LOW_INK)
        _shared_material.set_shader_parameter("crest_color", CREST_INK)
        var s := _surface()
        s.set_color(Color.WHITE)
        for i in STEPS:
            var a := float(i) / float(STEPS)
            var b := float(i + 1) / float(STEPS)
            _vertex(s, (a + b) * 0.5, 0.0, 0.0)
            _vertex(s, a, 1.0, 0.0)
            _vertex(s, b, 1.0, 0.0)
        s.index()
        _warning = s.commit()

        s = _surface()
        # Crista baixa e facetada; o limite exterior e interior usa o raio do dano.
        _arc(s, 0.0, 0.43, 0.0, 1.0, 0.0, 0.060, 0.58, STEPS)
        _arc(s, 0.43, 0.71, 0.0, 1.0, 0.060, 0.095, 1.0, STEPS)
        _arc(s, 0.71, 1.0, 0.0, 1.0, 0.095, 0.002, 0.76, STEPS)
        s.index()
        _sweep = s.commit()

    static func _surface() -> SurfaceTool:
        var s := SurfaceTool.new()
        s.begin(Mesh.PRIMITIVE_TRIANGLES)
        s.set_material(_shared_material)
        return s

    static func _arc(s: SurfaceTool, ri: float, ro: float, a0: float, a1: float, y0: float, y1: float, light: float, steps: int) -> void:
        s.set_color(Color(light, light, light, 1.0))
        for i in steps:
            var a := lerpf(a0, a1, float(i) / float(steps))
            var b := lerpf(a0, a1, float(i + 1) / float(steps))
            _vertex(s, a, ri, y0)
            _vertex(s, a, ro, y1)
            _vertex(s, b, ro, y1)
            _vertex(s, a, ri, y0)
            _vertex(s, b, ro, y1)
            _vertex(s, b, ri, y0)

    static func _vertex(s: SurfaceTool, angle_fraction: float, radius_fraction: float, y: float) -> void:
        var a := (2.0 * angle_fraction - 1.0) * 0.65
        s.set_uv(Vector2(angle_fraction, radius_fraction))
        s.add_vertex(Vector3(sin(a) * radius_fraction, y, cos(a) * radius_fraction))
