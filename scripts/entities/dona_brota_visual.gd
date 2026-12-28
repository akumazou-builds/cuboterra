extends Node3D
## Guardiã da gruta: apresentação original em malhas voxel compartilhadas.
## Base em Y=0, frente em -Z. O encontro chama set_pose enquanto ativo.

const BossSurface = preload("res://scripts/entities/boss_surface.gd")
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


static func _build_meshes() -> void:
    var sculpt := preload("res://scripts/entities/cave_sculpt.gd").new()
    sculpt.brota()
    _shared = sculpt.parts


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
