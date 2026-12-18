extends Node3D
## Guardiã da gruta: apresentação original em malhas voxel compartilhadas.
## Base em Y=0, frente em -Z. O encontro chama set_pose enquanto ativo.

const ROOT_DARK := Color("#4c4639")
const ROOT_WARM := Color("#775440")
const STEM := Color("#52724e")
const STEM_PALE := Color("#7c8d58")
const LEAF_DARK := Color("#315c48")
const LEAF_EDGE := Color("#7f965b")
const PETAL_SHADE := Color("#814965")
const PETAL_ROSE := Color("#ba6b73")
const PETAL_TIP := Color("#e3a981")
const HEART := Color("#e5bc75")
const EYE := Color("#fff1c3")
const BARK_EDGE := Color("#9b7354")
const BARK_GRAIN := Color("#574936")
const BUD_WARM := Color("#cb8b86")
const BUD_PALE := Color("#efbd96")
const BASE_STEM := Vector3(0.0, 0.29, 0.0)
const CROWN := Vector3(0.045, 1.18, -0.062)
const WILT_SECONDS := 0.72

static var _shared: Array[ArrayMesh] = []
var _stem: Node3D
var _crown: Node3D
var _petals: Array[Node3D] = []
var _leaves: Array[Node3D] = []
var _roots: Array[Node3D] = []
var _mood := 0.0
var _hit := 0.0
var _wilting := false
var _wilt_finished := false


func _ready() -> void:
    if _shared.is_empty():
        _build_meshes()
    _part(self, "Raízes fixas", Vector3.ZERO, 0)
    _stem = _part(self, "Caule", BASE_STEM, 1)
    _crown = _part(_stem, "Coração", CROWN, 2)
    for i in 4:
        var yaw := float(i) * PI * 0.5 + PI * 0.25
        var radial := Basis(Vector3.UP, yaw)
        var p := _part(_crown, "Pétala %d" % i, radial * Vector3(0.0, 0.30, -0.177), 3)
        p.rotation = Vector3(0.10, yaw, 0.0)
        _petals.append(p)
    for i in 2:
        var side := -1.0 if i == 0 else 1.0
        var leaf := _part(_stem, "Folha %d" % i, Vector3(-side * 0.10, 0.96, 0.09), 4)
        leaf.rotation = Vector3(0.05, side * 1.25, 0.0)
        _leaves.append(leaf)
        var root := _part(self, "Raiz móvel %d" % i, Vector3(-side * 0.13, 0.14, -0.05), 5)
        root.rotation.y = side * 1.03
        _roots.append(root)
    var actor := get_parent()
    if actor.has_signal("damaged"):
        actor.connect("damaged", _on_damaged)


func _on_damaged(amount: float) -> void:
    if not _wilting and amount > 0.0:
        _hit = maxf(_hit, lerpf(0.40, 1.0, clampf(amount / 8.0, 0.0, 1.0)))


## idle → windup → eruption → exposed. A pose morta inicia um Tween único.
func set_pose(delta: float, phase: StringName, progress: float = 0.0) -> void:
    if not self.is_node_ready() or _wilting:
        return
    if phase == &"dead":
        _wilt()
        return
    var dt := clampf(delta, 0.0, 0.1)
    if dt == 0.0 and phase == &"idle":
        _reset_idle()
        return
    var p := clampf(progress, 0.0, 1.0)
    _mood = fposmod(_mood + dt * 2.6, TAU)
    var press := 0.0
    var tilt := sin(_mood) * 0.022
    var sway := sin(_mood + 0.72) * 0.029
    var bell := 0.10 + sin(_mood) * 0.034
    var leaf := 0.05
    var curl := 0.0
    var squeeze := 0.0
    var tremor := 0.0
    var response := 19.0
    match phase:
        &"windup":
            var gather := smoothstep(0.02, 0.83, p)
            var warning := smoothstep(0.25, 0.89, p)
            tremor = sin(p * TAU * 7.0) * warning
            press = 0.18 * gather
            tilt += 0.15 * gather
            sway *= 1.0 - gather
            bell -= 0.52 * gather
            leaf -= 0.18 * gather
            curl = 0.43 * gather
            squeeze = 0.30 * gather
        &"eruption":
            var kick := 1.0 - smoothstep(0.17, 1.0, p)
            press = 0.085 * kick
            tilt -= 0.20 * kick
            bell = 0.16 + 0.51 * kick
            leaf += 0.28 * kick
            curl = -0.11 * kick
            squeeze = -0.28 * kick
            response = 27.0
        &"exposed":
            var rest := 1.0 - smoothstep(0.76, 1.0, p)
            press = 0.21 * rest
            tilt += 0.09 * rest
            sway += sin(p * TAU * 2.0) * 0.046 * (1.0 - p)
            bell += 0.53 * rest
            leaf -= 0.24 * rest
            curl = -0.04 * rest
            squeeze = -0.12 * rest
    if _hit > 0.001:
        tilt += 0.15 * _hit
        press += 0.044 * _hit
        _hit *= exp(-dt * 23.0)
    var blend := 1.0 - exp(-dt * response)
    _stem.rotation = _stem.rotation.lerp(Vector3(tilt, 0.0, sway + tremor * 0.033), blend)
    _stem.scale = _stem.scale.lerp(Vector3(1.0, 1.0 - press, 1.0), blend)
    _crown.rotation.z = lerpf(_crown.rotation.z, tremor * 0.051, blend)
    for i in _petals.size():
        var alternation := 1.0 if (i & 1) == 0 else -1.0
        var petal: Node3D = _petals[i]
        petal.rotation.x = lerpf(petal.rotation.x, bell + alternation * 0.037 * tremor, blend)
    for i in _leaves.size():
        var side := -1.0 if i == 0 else 1.0
        var fan: Node3D = _leaves[i]
        var root: Node3D = _roots[i]
        fan.rotation = fan.rotation.lerp(Vector3(leaf, side * (1.25 - squeeze * 0.55), side * 0.022 * tremor), blend)
        root.rotation = root.rotation.lerp(Vector3(curl + side * 0.054 * tremor, side * (1.03 - squeeze), 0.0), blend)


## Ao sair da área da luta o encontro para os ticks; não fica em preparação.
func _reset_idle() -> void:
    _mood = 0.0
    _hit = 0.0
    _stem.rotation = Vector3.ZERO
    _stem.scale = Vector3.ONE
    _crown.rotation = Vector3.ZERO
    for petal in _petals:
        petal.rotation.x = 0.10
    for i in _leaves.size():
        var side := -1.0 if i == 0 else 1.0
        _leaves[i].rotation = Vector3(0.05, side * 1.25, 0.0)
        _roots[i].rotation = Vector3(0.0, side * 1.03, 0.0)


func _wilt() -> void:
    _wilting = true
    var fall := create_tween().set_parallel(true)
    fall.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    fall.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
    fall.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
    fall.tween_property(_stem, "scale", Vector3(1.0, 0.64, 1.0), 0.64)
    fall.tween_property(_stem, "rotation", Vector3(0.42, 0.0, -0.29), 0.63)
    fall.tween_property(_crown, "rotation:z", -0.26, 0.52).set_delay(0.075)
    for i in _petals.size():
        fall.tween_property(_petals[i], "rotation:x", -0.25 + 0.045 * i, 0.45).set_delay(0.05 + 0.03 * i)
    for i in _leaves.size():
        var side := -1.0 if i == 0 else 1.0
        fall.tween_property(_leaves[i], "rotation", Vector3(-0.41, side * 0.88, side * 0.24), 0.47).set_delay(i * 0.085)
        fall.tween_property(_roots[i], "rotation", Vector3(-0.085, side * 1.45, 0.0), 0.52).set_delay(i * 0.04)
    fall.tween_callback(_finish_wilt).set_delay(WILT_SECONDS)


func _finish_wilt() -> void:
    _wilt_finished = true


static func _part(parent: Node3D, label: String, at: Vector3, mesh_index: int) -> Node3D:
    var pivot := Node3D.new()
    pivot.name = label
    pivot.position = at
    parent.add_child(pivot)
    var view := MeshInstance3D.new()
    view.mesh = _shared[mesh_index]
    view.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    pivot.add_child(view)
    return pivot


static func _surface(material: StandardMaterial3D) -> SurfaceTool:
    var out := SurfaceTool.new()
    out.begin(Mesh.PRIMITIVE_TRIANGLES)
    out.set_material(material)
    return out


static func _cache(surface: SurfaceTool) -> void:
    surface.index()
    _shared.append(surface.commit())


static func _box(surface: SurfaceTool, at: Vector3, extent: Vector3, tint: Color) -> void:
    var box := BoxMesh.new()
    box.size = extent
    var arrays := box.get_mesh_arrays()
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    surface.set_color(tint)
    for index in order:
        surface.set_normal(normals[index])
        surface.add_vertex(at + points[index])


static func _triangle(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
    surface.set_normal((c - a).cross(b - a).normalized())
    surface.add_vertex(a)
    surface.add_vertex(b)
    surface.add_vertex(c)


static func _quad(surface: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color) -> void:
    surface.set_color(tint)
    _triangle(surface, a, b, c)
    _triangle(surface, a, c, d)


## Lâmina com nervura central e contorno escalonado, com verso e bordas finos.
static func _blade(surface: SurfaceTool, spine: Array[Vector3], widths: Array[float], main: Color, tip: Color) -> void:
    const BACK := Vector3(0.0, -0.042, 0.0)
    for i in range(1, spine.size()):
        var joint: Vector3 = spine[i - 1]
        var end: Vector3 = spine[i]
        var left := joint + Vector3(-widths[i - 1], -0.05, 0.0)
        var right := joint + Vector3(widths[i - 1], -0.052, 0.0)
        var left_end := end + Vector3(-widths[i], -0.04, 0.0)
        var right_end := end + Vector3(widths[i], -0.047, 0.0)
        var tint := main.lerp(tip, float(i) / float(spine.size() - 1))
        _quad(surface, left, left_end, end, joint, tint)
        _quad(surface, joint, end, right_end, right, tint.darkened(0.14))
        _quad(surface, joint + BACK, end + BACK, left_end + BACK, left + BACK, tint.darkened(0.30))
        _quad(surface, right + BACK, right_end + BACK, end + BACK, joint + BACK, tint.darkened(0.26))
        _quad(surface, left, left + BACK, left_end + BACK, left_end, tint.darkened(0.18))
        _quad(surface, right_end, right_end + BACK, right + BACK, right, tint.lightened(0.10))
        if i == 1:
            _quad(surface, joint, joint + BACK, left + BACK, left, main)
            _quad(surface, right, right + BACK, joint + BACK, joint, main)
        if i == spine.size() - 1:
            _quad(surface, left_end, left_end + BACK, end + BACK, end, tip)
            _quad(surface, end, end + BACK, right_end + BACK, right_end, tip)


static func _build_meshes() -> void:
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.roughness = 0.91
    var ground := _surface(material)
    _box(ground, Vector3(0.0, 0.17, 0.0), Vector3(0.72, 0.34, 0.64), ROOT_DARK)
    _box(ground, Vector3(0.0, 0.305, 0.06), Vector3(0.57, 0.21, 0.48), ROOT_WARM)
    _box(ground, Vector3(-0.34, 0.095, 0.16), Vector3(0.38, 0.19, 0.22), ROOT_WARM)
    _box(ground, Vector3(-0.47, 0.054, 0.29), Vector3(0.29, 0.108, 0.18), ROOT_DARK)
    _box(ground, Vector3(0.31, 0.12, 0.22), Vector3(0.32, 0.24, 0.22), ROOT_WARM)
    _box(ground, Vector3(0.45, 0.067, 0.34), Vector3(0.34, 0.134, 0.21), ROOT_DARK)
    _box(ground, Vector3(0.14, 0.063, 0.45), Vector3(0.16, 0.126, 0.34), STEM)
    _box(ground, Vector3(-0.19, 0.35, 0.20), Vector3(0.16, 0.16, 0.16), STEM_PALE)
    _box(ground, Vector3(-0.419, 0.111, 0.274), Vector3(0.062, 0.027, 0.128), BARK_EDGE)
    _box(ground, Vector3(0.465, 0.133, 0.308), Vector3(0.074, 0.028, 0.111), BARK_EDGE)
    _cache(ground)

    var stalk := _surface(material)
    _box(stalk, Vector3(0.0, 0.25, 0.0), Vector3(0.36, 0.58, 0.34), STEM)
    _box(stalk, Vector3(-0.04, 0.57, -0.015), Vector3(0.31, 0.39, 0.29), LEAF_DARK)
    _box(stalk, Vector3(0.035, 0.83, -0.04), Vector3(0.27, 0.39, 0.25), STEM)
    _box(stalk, Vector3(0.047, 1.06, -0.06), Vector3(0.24, 0.29, 0.21), STEM_PALE)
    _box(stalk, Vector3(-0.15, 0.37, -0.13), Vector3(0.12, 0.27, 0.11), ROOT_WARM)
    _box(stalk, Vector3(0.11, 0.65, -0.14), Vector3(0.10, 0.25, 0.095), STEM_PALE)
    # Fendas descontínuas no caule, sem alterar o pivô ou o gesto de brotar.
    _box(stalk, Vector3(-0.14, 0.418, -0.181), Vector3(0.053, 0.147, 0.021), BARK_EDGE)
    _box(stalk, Vector3(-0.069, 0.646, -0.155), Vector3(0.045, 0.165, 0.021), BARK_GRAIN)
    _cache(stalk)

    var bud := _surface(material)
    _box(bud, Vector3(0.0, 0.07, -0.01), Vector3(0.56, 0.44, 0.50), ROOT_WARM)
    _box(bud, Vector3(0.0, 0.17, 0.04), Vector3(0.62, 0.28, 0.50), PETAL_SHADE)
    _box(bud, Vector3(0.0, 0.30, 0.01), Vector3(0.46, 0.21, 0.42), PETAL_ROSE)
    _box(bud, Vector3(0.0, 0.39, 0.014), Vector3(0.27, 0.15, 0.24), STEM_PALE)
    _box(bud, Vector3(0.0, 0.018, -0.23), Vector3(0.36, 0.22, 0.13), PETAL_SHADE)
    _box(bud, Vector3(0.0, -0.04, -0.303), Vector3(0.145, 0.095, 0.055), HEART)
    for side in [-1.0, 1.0]:
        _box(bud, Vector3(side * 0.146, 0.086, -0.267), Vector3(0.085, 0.081, 0.030), EYE)
        _box(bud, Vector3(side * 0.157, 0.086, -0.282), Vector3(0.028, 0.043, 0.022), ROOT_DARK)
        # Botões menores junto ao cálice, arredondados em dois degraus voxel.
        _box(bud, Vector3(side * 0.219, 0.322, -0.101), Vector3(0.127, 0.117, 0.140), BUD_WARM)
        _box(bud, Vector3(side * 0.215, 0.369, -0.111), Vector3(0.080, 0.071, 0.109), BUD_PALE)
    _cache(bud)

    var petal := _surface(material)
    _blade(petal, [Vector3(0.0, 0.0, 0.0), Vector3(0.0, -0.12, -0.075),
        Vector3(0.0, -0.27, -0.19), Vector3(0.014, -0.41, -0.26), Vector3(0.031, -0.52, -0.36)],
        [0.09, 0.18, 0.235, 0.193, 0.072], PETAL_SHADE, PETAL_TIP)
    _cache(petal)

    var fan := _surface(material)
    _blade(fan, [Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.14, -0.16), Vector3(0.0, 0.27, -0.28),
        Vector3(0.024, 0.33, -0.42), Vector3(0.037, 0.41, -0.57), Vector3(0.061, 0.49, -0.66)],
        [0.052, 0.18, 0.235, 0.178, 0.109, 0.028], LEAF_DARK, LEAF_EDGE)
    _cache(fan)

    var roots := _surface(material)
    _box(roots, Vector3(0.0, 0.034, -0.11), Vector3(0.25, 0.20, 0.26), ROOT_DARK)
    _box(roots, Vector3(0.035, 0.02, -0.26), Vector3(0.20, 0.16, 0.20), ROOT_WARM)
    _box(roots, Vector3(0.048, 0.003, -0.39), Vector3(0.16, 0.125, 0.18), ROOT_WARM)
    _box(roots, Vector3(0.11, -0.02, -0.51), Vector3(0.11, 0.087, 0.15), STEM_PALE)
    _box(roots, Vector3(-0.065, -0.005, -0.39), Vector3(0.10, 0.08, 0.12), STEM)
    _box(roots, Vector3(0.006, 0.137, -0.105), Vector3(0.139, 0.024, 0.049), BARK_EDGE)
    _cache(roots)


## O anúncio é uma marca 2D de raízes se fechando; a erupção 3D é outro efeito.
class RootWarning extends MeshInstance3D:
    const FLOOR_GAP := 0.035
    const SIDES := 24
    const RIM_START := 0.835
    const DARK_INK := Color("#402a22")
    const RIM_INK := Color("#fff3c0")
    const ROOT_INK := Color("#b27c53")
    const LEAF_INK := Color("#dce897")
    const PROGRAM := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;

uniform float travel = 0.0;
uniform float rim_start = 0.835;
uniform vec4 dark_ink : source_color;
uniform vec4 rim_ink : source_color;
uniform vec4 root_ink : source_color;
uniform vec4 leaf_ink : source_color;
varying vec2 soil;

void vertex() {
    soil = VERTEX.xz;
}

void fragment() {
    float radius = length(soil);
    if (radius >= rim_start) {
        // Borda dupla firme e clara desde o primeiro quadro, mesmo com piso escuro.
        float pale = step(0.88, radius) * (1.0 - step(0.96, radius));
        ALBEDO = mix(dark_ink.rgb, rim_ink.rgb, pale);
    } else {
        if (radius < 0.115) {
            discard;
        }
        // Seis raízes curvadas. O broto desliza apenas para o centro do disco.
        float turn = atan(soil.y, soil.x) * 0.95492966 + 0.16 + 0.36 * radius;
        float across = (fract(turn) - 0.5) * 1.04719755 * radius;
        float bud = mix(0.64, 0.25, travel);
        float diamond = abs(radius - bud) / 0.102 + abs(across - 0.016) / 0.058;
        float stem_width = mix(0.031, 0.021, radius);
        if (diamond < 1.0) {
            ALBEDO = mix(leaf_ink.rgb, dark_ink.rgb, smoothstep(0.72, 1.0, diamond));
        } else if (radius >= bud - 0.07 && abs(across) < stem_width) {
            float vein = 1.0 - step(stem_width * 0.43, abs(across));
            ALBEDO = mix(dark_ink.rgb, root_ink.rgb, vein);
        } else {
            discard;
        }
    }
}
"""
    static var _disk: ArrayMesh
    static var _material: ShaderMaterial
    var _ink: ShaderMaterial
    var _animation: Tween
    var _point := Vector3.ZERO
    var _radius := 0.0
    var _leaving := false

    func _init() -> void:
        hide()
        top_level = true
        cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        if _disk == null:
            _prepare()
        mesh = _disk
        _ink = _material.duplicate()
        material_override = _ink

    func _enter_tree() -> void:
        _leaving = false

    func _exit_tree() -> void:
        _leaving = true
        clear()

    func set_warning(point: Vector3, radius: float, duration: float) -> void:
        if _leaving or not is_inside_tree() or is_queued_for_deletion():
            return
        if not point.is_finite() or not is_finite(radius) or radius <= 0.0 or not is_finite(duration):
            clear()
            return
        if visible and _point == point and _radius == radius:
            return
        _cancel()
        _point = point
        _radius = radius
        global_transform = Transform3D(Basis.from_scale(Vector3(radius, 1.0, radius)), point + Vector3.UP * FLOOR_GAP)
        _set_travel(0.0)
        if duration > 0.0:
            _animation = create_tween().set_pause_mode(Tween.TWEEN_PAUSE_BOUND).set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
            _animation.tween_method(_set_travel, 0.0, 1.0, duration)
            _animation.finished.connect(_finish, CONNECT_ONE_SHOT)
        # visibility_changed pode limpar o sinal no mesmo quadro.
        show()

    func clear() -> void:
        _cancel()
        _point = Vector3.ZERO
        _radius = 0.0
        _set_travel(0.0)
        hide()

    func _cancel() -> void:
        if _animation != null:
            _animation.kill()
            _animation = null

    func _finish() -> void:
        _animation = null

    func _set_travel(value: float) -> void:
        _ink.set_shader_parameter("travel", value)

    static func _prepare() -> void:
        var shader := Shader.new()
        shader.code = PROGRAM
        _material = ShaderMaterial.new()
        _material.resource_name = "Dona Brota | raízes de aviso"
        _material.shader = shader
        _material.set_shader_parameter("travel", 0.0)
        _material.set_shader_parameter("rim_start", RIM_START)
        _material.set_shader_parameter("dark_ink", DARK_INK)
        _material.set_shader_parameter("rim_ink", RIM_INK)
        _material.set_shader_parameter("root_ink", ROOT_INK)
        _material.set_shader_parameter("leaf_ink", LEAF_INK)
        var vertices := PackedVector3Array([Vector3.ZERO])
        var order := PackedInt32Array()
        for i in SIDES:
            var theta := TAU * i / SIDES
            vertices.append(Vector3(cos(theta), 0.0, sin(theta)))
            order.append(0)
            order.append(i + 1)
            order.append((i + 1) % SIDES + 1)
        var arrays := []
        arrays.resize(Mesh.ARRAY_MAX)
        arrays[Mesh.ARRAY_VERTEX] = vertices
        arrays[Mesh.ARRAY_INDEX] = order
        _disk = ArrayMesh.new()
        _disk.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
        _disk.surface_set_material(0, _material)
