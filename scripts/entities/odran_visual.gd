extends Node3D
## Rei fossilizado, sem luz própria. O encontro conduz as poses.
signal fall_finished

const ROCK := Color("#465854")
const JADE := Color("#647b6c")
const PALE := Color("#91a69a")
const SHADE := Color("#364343")
const SASH := Color("#526657")
const BRASS := Color("#aa8d5e")
const GOLD := Color("#d5b784")
const CREST := Color("#e0d5b0")
const MARKS := [
    Color("#d2a56e"), Color("#9fb877"), Color("#b5a2cf"),
    Color("#7fbcb5"), Color("#bd805d"), Color("#dfb571"),
]
const HOME := Vector3(0.0, 0.51, 0.0)
const FALL_SECONDS := 0.77

static var _parts: Array[ArrayMesh] = []
static var _material: StandardMaterial3D
var _torso: MeshInstance3D
var _crown: MeshInstance3D
var _heart: MeshInstance3D
var _guards: Array[MeshInstance3D] = []
var _drapes: Array[MeshInstance3D] = []
var _second := false
var _time := 0.0
var _hit := 0.0
var _dying := false


func _ready() -> void:
    if _parts.is_empty():
        _make()
    _part(self, &"Legs", Vector3.ZERO, 0)
    _torso = _part(self, &"Monarch", HOME, 1)
    _crown = _part(_torso, &"BrokenCrown", Vector3(0.0, 1.26, -0.06), 2)
    _heart = _part(_torso, &"SixSeals", Vector3(0.0, 0.76, -0.345), 3)
    for i in 2:
        var side := float(i * 2 - 1)
        var guard := _part(_torso, &"LeftSleeve" if i == 0 else &"RightSleeve",
            Vector3(side * 0.62, 0.85, 0.015), 4)
        _guards.append(guard)
        var drape := _part(_torso, &"LeftMantle" if i == 0 else &"RightMantle",
            Vector3(side * 0.47, 0.24, -0.27), 5)
        drape.scale.x = -side
        _drapes.append(drape)
    _neutral()
    var actor := get_parent()
    if actor.has_signal("damaged"):
        actor.connect("damaged", damaged)


## O core troca a postura ao iniciar o aviso da segunda etapa, nunca no meio do golpe.
func set_ritual_stage(second: bool) -> void:
    _second = second


func damaged(amount: float) -> void:
    if not _dying and amount > 0.0:
        _hit = maxf(_hit, lerpf(0.36, 1.0, clampf(amount / 11.0, 0.0, 1.0)))


func set_pose(delta: float, phase: StringName, progress: float = 0.0) -> void:
    if not is_node_ready() or _dying:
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
    var stage := 1.0 if _second else 0.0
    _time = fposmod(_time + dt * 1.9, TAU)
    var dip := sin(_time) * 0.013 + stage * 0.067
    var lean := sin(_time + 0.31) * 0.018 + stage * 0.077
    var turn := -stage * 0.105
    var head := -stage * 0.07
    var guard := 0.23 + 0.16 * stage
    var sleeve := 0.0
    var flare := 0.0
    var ripple := 0.0
    var rate := 17.0
    match phase:
        &"windup":
            var brace := smoothstep(0.02, 0.82, p)
            ripple = sin(p * TAU * 5.0) * smoothstep(0.42, 0.88, p)
            dip += brace * (0.12 + 0.075 * stage)
            lean -= brace * 0.15
            head += brace * 0.13
            guard += brace * 0.65
            sleeve += brace * 0.26
            flare -= brace * 0.20
        &"ring":
            var release := 1.0 - smoothstep(0.32, 0.98, p)
            dip -= 0.075 * release
            lean += 0.18 * release
            guard -= (0.72 + 0.15 * stage) * release
            sleeve = -0.34 * release
            flare = 0.49 * release
            head -= 0.10 * release
            rate = 28.0
        &"exposed":
            var brittle := 1.0 - smoothstep(0.77, 1.0, p)
            dip += 0.19 * brittle
            lean += 0.12 * brittle
            guard -= 0.66 * brittle
            sleeve = -0.28 * brittle
            flare = 0.63 * brittle
            head += (0.26 + 0.075 * stage) * brittle
            turn -= 0.085 * brittle
    dip += _hit * 0.051
    lean -= _hit * 0.24
    _hit *= exp(-21.0 * dt)
    var t := 1.0 - exp(-rate * dt)
    _torso.position.y = lerpf(_torso.position.y, HOME.y - dip, t)
    _torso.rotation = _torso.rotation.lerp(Vector3(lean, turn, ripple * 0.026), t)
    _crown.rotation = _crown.rotation.lerp(Vector3(head, -turn * 0.79, -0.037 * stage), t)
    _heart.scale = _heart.scale.lerp(Vector3(1.0 + flare * 0.13, 1.0 + flare * 0.10, 1.0), t)
    for i in 2:
        var side := float(i * 2 - 1)
        _guards[i].rotation = _guards[i].rotation.lerp(
            Vector3(sleeve, side * (guard + ripple * 0.025), side * (0.08 + flare * 0.47)), t)
        _drapes[i].rotation.y = lerpf(_drapes[i].rotation.y, -side * (0.16 + flare), t)


func _neutral() -> void:
    _time = 0.0
    _hit = 0.0
    var stage := 1.0 if _second else 0.0
    _torso.position = HOME - Vector3.UP * (stage * 0.067)
    _torso.rotation = Vector3(stage * 0.077, -stage * 0.105, 0.0)
    _crown.rotation = Vector3(-stage * 0.07, stage * 0.083, -stage * 0.037)
    _heart.scale = Vector3.ONE
    for i in 2:
        var side := float(i * 2 - 1)
        _guards[i].rotation = Vector3(0.0, side * (0.23 + 0.16 * stage), side * 0.08)
        _drapes[i].rotation = Vector3(0.0, -side * 0.16, 0.0)


func _fall() -> void:
    _dying = true
    var f := create_tween().set_parallel()
    f.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    f.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
    f.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
    f.tween_property(_torso, "position", Vector3(0.055, 0.41, 0.08), 0.67)
    f.tween_property(_torso, "rotation", Vector3(-0.33, 0.062, -0.24), 0.67)
    f.tween_property(_torso, "scale", Vector3(0.92, 0.72, 0.93), 0.67)
    f.tween_property(_crown, "rotation", Vector3(0.49, 0.12, -0.15), 0.54).set_delay(0.08)
    f.tween_property(_heart, "scale", Vector3(0.72, 0.60, 0.91), 0.51)
    for i in 2:
        var side := float(i * 2 - 1)
        f.tween_property(_guards[i], "rotation", Vector3(0.45, side * 0.48, side * 0.36), 0.54).set_delay(i * 0.08)
        f.tween_property(_drapes[i], "rotation:y", -side * 0.57, 0.49).set_delay(i * 0.046)
    f.tween_callback(fall_finished.emit).set_delay(FALL_SECONDS)


static func _part(parent: Node3D, label: StringName, p: Vector3, index: int) -> MeshInstance3D:
    var m := MeshInstance3D.new()
    m.name = label
    m.position = p
    m.mesh = _parts[index]
    m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(m)
    return m


static func _model_material() -> StandardMaterial3D:
    if _material == null:
        _material = StandardMaterial3D.new()
        _material.resource_name = "Odran | pedra-jade e ouro antigo"
        _material.vertex_color_use_as_albedo = true
        _material.vertex_color_is_srgb = true
        _material.roughness = 0.93
        _material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    return _material


static func _make() -> void:
    var s := _surface(_model_material())
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.37, 0.10, -0.066), Vector3(0.45, 0.20, 0.63), SHADE)
        _box(s, Vector3(side * 0.37, 0.28, 0.032), Vector3(0.36, 0.24, 0.41), ROCK)
        _box(s, Vector3(side * 0.37, 0.12, -0.36), Vector3(0.31, 0.095, 0.09), BRASS)
    _box(s, Vector3(0.0, 0.40, 0.02), Vector3(1.06, 0.21, 0.47), SASH)
    _parts.append(_finish(s))

    s = _surface(_material)
    _box(s, Vector3(0.0, 0.58, 0.052), Vector3(1.09, 1.06, 0.60), ROCK)
    _box(s, Vector3(0.0, 0.27, 0.03), Vector3(1.16, 0.33, 0.66), SASH)
    _box(s, Vector3(0.0, 0.99, 0.04), Vector3(1.25, 0.27, 0.59), JADE)
    _box(s, Vector3(0.0, 1.20, 0.02), Vector3(0.58, 0.26, 0.43), SHADE)
    _box(s, Vector3(0.0, 0.37, -0.308), Vector3(0.97, 0.075, 0.096), BRASS)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.51, 0.97, -0.284), Vector3(0.22, 0.20, 0.19), GOLD)
        _box(s, Vector3(side * 0.37, 0.63, 0.328), Vector3(0.12, 0.88, 0.083), JADE)
    # Filetes incrustados na pedra, sem emissão e sem ampliar o contorno.
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.435, 0.69, -0.249), Vector3(0.052, 0.38, 0.021), PALE)
        _box(s, Vector3(side * 0.382, 0.84, -0.251), Vector3(0.082, 0.042, 0.021), GOLD)
        _box(s, Vector3(side * 0.326, 0.49, -0.251), Vector3(0.129, 0.042, 0.021), BRASS)
    _parts.append(_finish(s))

    s = _surface(_material)
    # Elmo estreito, coroa irregular com dente quebrado: não é um capacete simétrico.
    _box(s, Vector3(0.0, 0.19, 0.007), Vector3(0.67, 0.43, 0.55), JADE)
    _box(s, Vector3(0.0, 0.245, -0.271), Vector3(0.60, 0.13, 0.074), SHADE)
    _box(s, Vector3(0.0, 0.116, -0.293), Vector3(0.38, 0.15, 0.10), PALE)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.177, 0.246, -0.308), Vector3(0.15, 0.046, 0.047), CREST)
    _box(s, Vector3(0.0, 0.415, 0.004), Vector3(0.75, 0.134, 0.59), BRASS)
    _box(s, Vector3(-0.27, 0.545, -0.025), Vector3(0.139, 0.19, 0.48), GOLD)
    _box(s, Vector3(-0.02, 0.574, -0.233), Vector3(0.15, 0.23, 0.095), GOLD)
    _box(s, Vector3(0.238, 0.495, -0.219), Vector3(0.124, 0.11, 0.14), BRASS)
    _box(s, Vector3(0.278, 0.456, 0.142), Vector3(0.113, 0.091, 0.20), PALE)
    # Fissura em degraus: deixa o encaixe da mandíbula e os olhos livres.
    _box(s, Vector3(0.225, 0.181, -0.271), Vector3(0.104, 0.018, 0.017), SHADE)
    _box(s, Vector3(0.266, 0.157, -0.271), Vector3(0.020, 0.051, 0.017), SHADE)
    _box(s, Vector3(-0.19, 0.437, -0.298), Vector3(0.083, 0.055, 0.015), CREST)
    _parts.append(_finish(s))

    s = _surface(_material)
    _box(s, Vector3.ZERO, Vector3(0.66, 0.48, 0.11), SHADE)
    _box(s, Vector3(0.0, 0.0, -0.055), Vector3(0.54, 0.39, 0.055), BRASS)
    _box(s, Vector3(0.0, 0.0, -0.085), Vector3(0.47, 0.33, 0.033), ROCK)
    for i in MARKS.size():
        var at := Vector3(float(i % 3 - 1) * 0.148, 0.083 if i < 3 else -0.081, -0.114)
        _box(s, at, Vector3(0.092, 0.094, 0.034), MARKS[i])
        _box(s, at + Vector3(-0.012, 0.017, -0.018), Vector3(0.039, 0.023, 0.007),
            MARKS[i].lerp(CREST, 0.44))
    _parts.append(_finish(s))

    s = _surface(_material)
    _box(s, Vector3(0.0, 0.061, 0.005), Vector3(0.39, 0.25, 0.56), JADE)
    _box(s, Vector3(0.0, -0.207, -0.087), Vector3(0.42, 0.45, 0.42), ROCK)
    _box(s, Vector3(0.0, -0.387, -0.129), Vector3(0.407, 0.16, 0.43), BRASS)
    _box(s, Vector3(0.0, -0.512, -0.16), Vector3(0.31, 0.19, 0.34), PALE)
    _box(s, Vector3(0.0, 0.048, -0.277), Vector3(0.28, 0.094, 0.058), GOLD)
    _box(s, Vector3(0.0, -0.197, -0.301), Vector3(0.19, 0.105, 0.018), JADE)
    _box(s, Vector3(0.0, -0.197, -0.311), Vector3(0.073, 0.069, 0.012), PALE)
    _parts.append(_finish(s))

    s = _surface(_material)
    _box(s, Vector3(0.19, 0.189, 0.013), Vector3(0.39, 0.54, 0.13), JADE)
    _box(s, Vector3(0.17, 0.074, -0.054), Vector3(0.25, 0.18, 0.042), BRASS)
    _box(s, Vector3(0.148, 0.320, -0.053), Vector3(0.22, 0.154, 0.049), SASH)
    _parts.append(_finish(s))


static func _surface(material: Material) -> SurfaceTool:
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    s.set_material(material)
    return s


static func _finish(s: SurfaceTool) -> ArrayMesh:
    s.index()
    return s.commit()


static func _box(s: SurfaceTool, p: Vector3, size: Vector3, tint: Color) -> void:
    var b := BoxMesh.new()
    b.size = size
    var arrays := b.get_mesh_arrays()
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    s.set_color(tint)
    for idx in order:
        s.set_normal(normals[idx])
        s.add_vertex(p + points[idx])


## Coroa do golpe: lacuna local +Z, alinhada ao ponto seguro do core.
## UV.x percorre só o arco nocivo; UV.y guarda posição entre os dois raios.
class CrownVisual extends MeshInstance3D:
    const FLOOR_GAP := 0.031
    const STEPS := 56
    const PROGRAM := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform float radius_in = 0.0;
uniform float radius_out = 1.0;
uniform float gap_half_angle = 0.65;
uniform float travel = 0.0;
uniform vec4 pale : source_color = vec4(0.88, 0.92, 0.72, 1.0);
uniform vec4 moss : source_color = vec4(0.37, 0.53, 0.45, 1.0);
void vertex() {
    float theta = gap_half_angle + UV.x * (6.28318530718 - 2.0 * gap_half_angle);
    float r = mix(radius_in, radius_out, UV.y);
    VERTEX.x = sin(theta) * r;
    VERTEX.z = cos(theta) * r;
}
void fragment() {
    ALBEDO = mix(moss.rgb, pale.rgb, COLOR.r * (1.0 - 0.29 * travel));
}
"""
    static var _shared: ShaderMaterial
    static var _warning: ArrayMesh
    static var _ring: ArrayMesh
    var _ink: ShaderMaterial
    var _radius := 0.0

    func _init() -> void:
        top_level = true
        hide()
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if _shared == null:
            _make_pattern()
        _ink = _shared.duplicate()
        material_override = _ink

    func set_warning(origin: Vector3, gap_axis: Vector3, reach: float, gap_half_angle: float, _duration: float = 0.0) -> void:
        if not _valid(origin, gap_axis, 0.0, reach, gap_half_angle):
            clear()
            return
        _shape(_warning, origin, gap_axis, 0.0, reach, gap_half_angle, 0.0)

    func set_ring(origin: Vector3, gap_axis: Vector3, inner: float, outer: float, gap_half_angle: float, progress: float) -> void:
        if not _valid(origin, gap_axis, inner, outer, gap_half_angle) or not is_finite(progress):
            clear()
            return
        _shape(_ring, origin, gap_axis, inner, outer, gap_half_angle, clampf(progress, 0.0, 1.0))

    func clear() -> void:
        hide()

    func _shape(geometry: ArrayMesh, origin: Vector3, heading: Vector3, inner: float, outer: float, angle: float, p: float) -> void:
        var axis := Vector3(heading.x, 0.0, heading.z).normalized()
        var tangent := Vector3(axis.z, 0.0, -axis.x)
        global_transform = Transform3D(Basis(tangent, Vector3.UP, axis), origin + Vector3.UP * FLOOR_GAP)
        if mesh != geometry:
            mesh = geometry
        _ink.set_shader_parameter("radius_in", inner)
        _ink.set_shader_parameter("radius_out", outer)
        _ink.set_shader_parameter("gap_half_angle", angle)
        _ink.set_shader_parameter("travel", p)
        if outer > _radius:
            _radius = outer
            custom_aabb = AABB(Vector3(-outer, 0.0, -outer), Vector3(2.0 * outer, 0.17, 2.0 * outer))
        show()

    static func _valid(at: Vector3, heading: Vector3, inner: float, outer: float, angle: float) -> bool:
        return at.is_finite() and heading.is_finite() and not Vector2(heading.x, heading.z).is_zero_approx() \
            and is_finite(inner) and is_finite(outer) and is_finite(angle) and inner >= 0.0 and outer > inner \
            and angle > 0.0 and angle < PI

    static func _make_pattern() -> void:
        var shader := Shader.new()
        shader.code = PROGRAM
        _shared = ShaderMaterial.new()
        _shared.shader = shader
        var s := _pattern_surface()
        # Dois trilhos claros deixam a lacuna visível e o piso sem revestimento.
        _band(s, 0.963, 1.0, 0.0, 1.0, 0.0, 0.008, 1.0, STEPS)
        _band(s, 0.54, 0.563, 0.021, 0.979, 0.0, 0.004, 0.56, STEPS)
        _band(s, 0.26, 0.962, 0.0, 0.024, 0.004, 0.008, 0.98, 2)
        _band(s, 0.26, 0.962, 0.976, 1.0, 0.004, 0.008, 0.98, 2)
        s.index()
        _warning = s.commit()
        s = _pattern_surface()
        _band(s, 0.0, 0.41, 0.0, 1.0, 0.001, 0.066, 0.63, STEPS)
        _band(s, 0.41, 0.72, 0.0, 1.0, 0.066, 0.096, 1.0, STEPS)
        _band(s, 0.72, 1.0, 0.0, 1.0, 0.096, 0.001, 0.79, STEPS)
        s.index()
        _ring = s.commit()

    static func _pattern_surface() -> SurfaceTool:
        var s := SurfaceTool.new()
        s.begin(Mesh.PRIMITIVE_TRIANGLES)
        s.set_material(_shared)
        return s

    static func _band(s: SurfaceTool, r0: float, r1: float, a0: float, a1: float, y0: float, y1: float, light: float, steps: int) -> void:
        s.set_color(Color(light, light, light, 1.0))
        for i in steps:
            var a := lerpf(a0, a1, float(i) / float(steps))
            var b := lerpf(a0, a1, float(i + 1) / float(steps))
            _v(s, a, r0, y0)
            _v(s, a, r1, y1)
            _v(s, b, r1, y1)
            _v(s, a, r0, y0)
            _v(s, b, r1, y1)
            _v(s, b, r0, y0)

    static func _v(s: SurfaceTool, a: float, r: float, y: float) -> void:
        var angle := 0.65 + a * (TAU - 1.30)
        s.set_uv(Vector2(a, r))
        s.add_vertex(Vector3(sin(angle) * r, y, cos(angle) * r))


## Pórtico reparado: apenas duas colunas e verga alta, sem porta ou viga no chão.
class PalaceVisual extends MeshInstance3D:
    const BASE := Color("#65776a")
    const STONE_GOLD := Color("#a69167")
    const GILT := Color("#d4b882")
    const TRIM := Color("#94a394")
    static var _shape: ArrayMesh

    func _init() -> void:
        if _shape == null:
            _shape = _make_portico()
        mesh = _shape
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

    static func _make_portico() -> ArrayMesh:
        var mat := StandardMaterial3D.new()
        mat.resource_name = "Jardim restaurado | pórtico de ouro envelhecido"
        mat.vertex_color_use_as_albedo = true
        mat.vertex_color_is_srgb = true
        mat.roughness = 0.96
        mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
        var s := SurfaceTool.new()
        s.begin(Mesh.PRIMITIVE_TRIANGLES)
        s.set_material(mat)
        for side in [-1, 1]:
            _box(s, Vector3(side * 0.99, 0.11, 0.02), Vector3(0.46, 0.22, 0.51), BASE)
            _box(s, Vector3(side * 0.99, 0.27, 0.02), Vector3(0.41, 0.11, 0.44), STONE_GOLD)
            _box(s, Vector3(side * 0.99, 1.03, 0.025), Vector3(0.29, 1.48, 0.29), TRIM)
            _box(s, Vector3(side * 1.001, 1.04, -0.122), Vector3(0.075, 1.35, 0.064), STONE_GOLD)
            _box(s, Vector3(side * 0.97, 1.83, 0.026), Vector3(0.40, 0.17, 0.36), GILT)
            _box(s, Vector3(side * 0.74, 1.984, 0.026), Vector3(0.51, 0.15, 0.35), BASE)
            _box(s, Vector3(side * 0.46, 2.097, 0.026), Vector3(0.50, 0.13, 0.35), STONE_GOLD)
        _box(s, Vector3(0.0, 2.199, 0.026), Vector3(0.61, 0.12, 0.34), GILT)
        _box(s, Vector3(0.0, 2.292, -0.035), Vector3(0.222, 0.10, 0.24), TRIM)
        s.index()
        return s.commit()

    static func _box(s: SurfaceTool, at: Vector3, size: Vector3, tint: Color) -> void:
        var b := BoxMesh.new()
        b.size = size
        var arrays := b.get_mesh_arrays()
        var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
        var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
        var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
        s.set_color(tint)
        for idx in indices:
            s.set_normal(normals[idx])
            s.add_vertex(at + points[idx])
