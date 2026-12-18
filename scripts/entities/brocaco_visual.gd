extends Node3D
## Presentation only. Forward is local -Z; the base is at ground level.
## O encontro dirige as poses ativas. A queda usa um Tween local finito,
## pausável e ligado a este nó; não há processamento no modelo parado.

const BASALT := Color("#35333c")
const SLATE := Color("#58505b")
const DUST := Color("#7e7070")
const IRON := Color("#332a2b")
const COPPER := Color("#aa6040")
const EDGE := Color("#d88f57")
const CRACK := Color("#ffc879")
const ORE_GREY := Color("#a49a95")
const PATINA := Color("#67433d")
const MACHINED_EDGE := Color("#e5a26f")

const FOOT_Y := 0.48
const DRILL_REST := -0.22
const DEATH_SETTLE := 0.62
const DRILL_BRAKE := 0.38

const LAMP_STEPS := 12
const LAMP_RECESS := Color("#35232c")
const LAMP_QUIET := Color("#b78655")
const LAMP_READY := CRACK
const LAMP_BURST := Color("#ffebac")
enum LampCue { QUIET, WINDUP, CHARGE, STUNNED }
const LAMP_PROGRAM := """
shader_type spatial;
render_mode unshaded, shadows_disabled;

uniform int cue_mode = 0;
uniform float cue_fill = 0.0;
uniform vec4 recess_ink : source_color;
uniform vec4 quiet_ink : source_color;
uniform vec4 ready_ink : source_color;
uniform vec4 burst_ink : source_color;
varying vec2 gauge;

void vertex() {
    // Os dois visores são caixas da malha existente. A carga corre de dentro para fora.
    gauge = vec2((abs(VERTEX.x) - 0.215) / 0.13, (VERTEX.y - 0.0605) / 0.079);
}

float band(float at, float lo, float hi) {
    return step(lo, at) * (1.0 - step(hi, at));
}

void fragment() {
    float u = gauge.x;
    float v = gauge.y;
    vec3 ink = recess_ink.rgb;
    if (cue_mode == 1) {
        float module = band(fract(u * 3.0), 0.11, 0.89) * band(v, 0.12, 0.88);
        float limit = mix(0.14, 1.0, cue_fill);
        vec3 bed = mix(recess_ink.rgb, quiet_ink.rgb, 0.36);
        ink = mix(ink, mix(bed, ready_ink.rgb, 1.0 - step(limit, u)), module);
    } else if (cue_mode == 2) {
        // Sem divisões na investida: silhueta de luz cheia sobre o metal.
        ink = mix(ink, burst_ink.rgb, band(u, 0.035, 0.965) * band(v, 0.06, 0.94));
    } else if (cue_mode == 3) {
        // Circuito partido: dois traços oblíquos separados, e não uma piscada.
        float break_gap = band(u, 0.075, 0.43) + band(u, 0.58, 0.925);
        float diagonal = 0.70 - 0.40 * u - 0.085 * step(0.55, u);
        ink = mix(ink, ready_ink.rgb, break_gap * (1.0 - step(0.17, abs(v - diagonal))));
    } else {
        ink = mix(ink, quiet_ink.rgb, band(u, 0.16, 0.80) * band(v, 0.35, 0.65));
    }
    ALBEDO = ink;
}
"""

static var _shared_meshes: Array[ArrayMesh] = []
static var _drill_hit_bounds: AABB
static var _lamp_shader: Shader
var _body: Node3D
var _head: Node3D
var _drill: Node3D
var _lamp: MeshInstance3D
var _lamp_ink: ShaderMaterial
var _lamp_mode := LampCue.QUIET
var _lamp_step := 0
var _legs: Array[Node3D] = []
var _tread_lift := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
var _stride := 0.0
var _breath := 0.0
var _spin := 0.0
var _spin_rate := 0.6
var _hit_recoil := 0.0
var _falling := false
var _death_finished := false


func _ready() -> void:
    if _shared_meshes.is_empty():
        _build_meshes()
    _body = _part(self, "Carapace", Vector3(0.0, 0.94, 0.0), 0)
    _head = _part(_body, "Visor", Vector3(0.0, 0.17, -0.49), 1)
    _drill = _part(_head, "Borer", Vector3(0.0, -0.11, DRILL_REST), 2)
    _lamp = _part(_head, "AmberEyes", Vector3.ZERO, 4).get_child(0) as MeshInstance3D
    _prepare_lamp()
    for x in [-1.0, 1.0]:
        for z in [-1.0, 1.0]:
            _legs.append(_part(self, "Tread", Vector3(0.48 * x, FOOT_Y, 0.40 * z), 3))
    var actor := get_parent()
    if actor.has_signal("damaged"):
        actor.connect("damaged", _on_damaged)
    set_process(false)


## Mede a interseção com a broca na pose atual. Args em espaço do mundo;
## o limite do segmento já leva em conta a parede mais próxima.
func drill_hit_distance(origin: Vector3, end: Vector3) -> float:
    if _drill == null or not origin.is_finite() or not end.is_finite():
        return -1.0
    var pivot := _drill.global_transform
    var inverse := pivot.affine_inverse()
    var local_origin := inverse * origin
    if _drill_hit_bounds.has_point(local_origin):
        return 0.0
    var hit: Variant = _drill_hit_bounds.intersects_segment(local_origin, inverse * end)
    if hit == null:
        return -1.0
    var point: Vector3 = hit
    return origin.distance_to(pivot * point)


func _on_damaged(amount: float) -> void:
    if not _falling and amount > 0.0:
        _hit_recoil = maxf(_hit_recoil, lerpf(0.38, 1.0, clampf(amount / 7.0, 0.0, 1.0)))


func set_pose(delta: float, motion: float, phase: StringName, phase_progress: float = 0.0) -> void:
    if not self.is_node_ready() or _falling:
        return
    if phase == &"dead":
        _collapse()
        return
    var dt := clampf(delta, 0.0, 0.1)
    var progress := clampf(phase_progress, 0.0, 1.0)
    var step := clampf(motion, 0.0, 1.0)
    var lean := 0.0
    var roll := 0.0
    var displacement := 0.0
    var head_pitch := 0.0
    var head_roll := 0.0
    var crouch := 0.0
    var brace := 0.0
    var spread := 0.0
    var eye_squint := 1.0
    var extension := DRILL_REST
    var spin_speed := 0.6 + step * 3.0
    var response := 20.0
    _breath = fposmod(_breath + dt * 3.05, TAU)
    match phase:
        &"windup":
            step = 0.0
            # Firma as patas, recua a carapaça e só então aponta a broca.
            brace = smoothstep(0.0, 0.63, progress)
            var launch := smoothstep(0.51, 1.0, progress)
            lean = 0.13 * brace - 0.28 * launch
            crouch = 0.085 * brace + 0.085 * launch
            displacement = 0.105 * brace - 0.14 * launch
            head_pitch = 0.13 * brace - 0.20 * launch
            extension += 0.045 * brace - 0.079 * launch
            spin_speed = lerpf(2.0, 30.0, smoothstep(0.0, 1.0, progress))
        &"charge":
            step = maxf(step, 0.7)
            crouch = 0.135
            lean = -0.15
            displacement = -0.036
            head_pitch = -0.044
            extension -= 0.036
            spin_speed = 33.0
        &"stunned":
            step = 0.0
            var recoil := smoothstep(0.0, 0.07, progress) * (1.0 - smoothstep(0.08, 0.38, progress))
            var wobble := minf(progress / 0.42, 1.0)
            var sway := sin(wobble * TAU * 2.1) * (1.0 - wobble) * (1.0 - wobble)
            crouch = lerpf(0.25, 0.16, smoothstep(0.77, 1.0, progress))
            lean = lerpf(-0.08, 0.22, recoil)
            roll = sway * 0.18
            displacement = 0.105 * recoil
            head_pitch = -0.30 + 0.16 * recoil
            head_roll = -0.28 * sway
            extension += 0.046 * recoil
            brace = 0.46
            spread = 0.078
            eye_squint = 0.68
            spin_speed = lerpf(8.0, 0.0, smoothstep(0.0, 0.31, progress))
            response = 25.0
        &"recover":
            step = 0.0
            var release := 1.0 - smoothstep(0.10, 1.0, progress)
            crouch = 0.17 * release
            lean = 0.10 * release
            displacement = 0.09 * release
            head_pitch = -0.13 * release
            extension += 0.043 * release
            brace = 0.55 * release
            spin_speed = lerpf(8.0, 0.6, smoothstep(0.0, 1.0, progress))
    if _hit_recoil > 0.001:
        head_pitch += 0.13 * _hit_recoil
        displacement += 0.060 * _hit_recoil
        _hit_recoil *= exp(-dt * 24.0)
    var blend := 1.0 - exp(-dt * response)
    _stride = fposmod(_stride + dt * (11.0 + 7.0 * step) * step, TAU)
    var tread := sin(_stride) * step
    var breath := sin(_breath) * 0.016 * (1.0 - 0.75 * step)
    var height := 0.94 + breath + absf(tread) * 0.046 - crouch
    _body.position = _body.position.lerp(Vector3(0.0, height, displacement), blend)
    _body.rotation.x = lerpf(_body.rotation.x, lean, blend)
    _body.rotation.z = lerpf(_body.rotation.z, roll + tread * 0.05, blend)
    _head.rotation.x = lerpf(_head.rotation.x, head_pitch, blend)
    _head.rotation.z = lerpf(_head.rotation.z, head_roll, blend)
    _drill.position.z = lerpf(_drill.position.z, extension, blend)
    var next_rate := lerpf(_spin_rate, spin_speed, 1.0 - exp(-dt * 17.0))
    _spin = fposmod(_spin + dt * 0.5 * (_spin_rate + next_rate), TAU)
    _spin_rate = next_rate
    _drill.rotation.z = _spin
    _lamp.scale.y = lerpf(_lamp.scale.y, eye_squint, blend)
    _update_lamp(phase, progress)
    _pose_treads(step, brace, spread, blend)


func _prepare_lamp() -> void:
    if _lamp_shader == null:
        _lamp_shader = Shader.new()
        _lamp_shader.code = LAMP_PROGRAM
    _lamp_ink = ShaderMaterial.new()
    _lamp_ink.shader = _lamp_shader
    _lamp_ink.set_shader_parameter("recess_ink", LAMP_RECESS)
    _lamp_ink.set_shader_parameter("quiet_ink", LAMP_QUIET)
    _lamp_ink.set_shader_parameter("ready_ink", LAMP_READY)
    _lamp_ink.set_shader_parameter("burst_ink", LAMP_BURST)
    _lamp_ink.set_shader_parameter("cue_mode", _lamp_mode)
    _lamp_ink.set_shader_parameter("cue_fill", 0.0)
    _lamp.material_override = _lamp_ink


func _update_lamp(phase: StringName, progress: float) -> void:
    var mode := LampCue.QUIET
    var step := 0
    match phase:
        &"windup":
            mode = LampCue.WINDUP
            step = int(progress * LAMP_STEPS)
        &"charge":
            mode = LampCue.CHARGE
        &"stunned":
            mode = LampCue.STUNNED
    # No preparo mudamos só 12 níveis; nos outros estados apenas na transição.
    if mode != _lamp_mode:
        _lamp_mode = mode
        _lamp_ink.set_shader_parameter("cue_mode", mode)
    if step != _lamp_step:
        _lamp_step = step
        _lamp_ink.set_shader_parameter("cue_fill", float(step) / float(LAMP_STEPS))


## Trote diagonal: cada par compartilha o apoio; só as patas em retorno sobem.
func _pose_treads(step: float, brace: float, spread: float, blend: float) -> void:
    var cycle := _stride / TAU
    var a := _tread_cycle(cycle) * step
    var b := _tread_cycle(fposmod(cycle + 0.5, 1.0)) * step
    for i in _legs.size():
        var leg: Node3D = _legs[i]
        var side := -1.0 if i < 2 else 1.0
        var front := -1.0 if (i & 1) == 0 else 1.0
        var pose := a if i == 0 or i == 3 else b
        var new_pitch := lerpf(leg.rotation.x, pose.z - front * 0.14 * brace, blend)
        var previous := leg.position
        _tread_lift[i] = lerpf(_tread_lift[i], pose.y, blend)
        leg.rotation.x = new_pitch
        leg.position = Vector3(
            lerpf(previous.x, side * (0.48 + spread + 0.035 * brace), blend),
            _planted_y(new_pitch) + _tread_lift[i],
            lerpf(previous.z, front * (0.40 + 0.064 * brace) + pose.x, blend))


static func _tread_cycle(cycle: float) -> Vector3:
    var pitch := sin(cycle * TAU) * 0.32
    if cycle <= 0.58:
        return Vector3(lerpf(-0.21, 0.22, cycle / 0.58), 0.0, pitch)
    var swing := (cycle - 0.58) / 0.42
    return Vector3(lerpf(0.22, -0.21, smoothstep(0.0, 1.0, swing)), sin(swing * PI) * 0.15, pitch)


## Altura do pivô para que sola e biqueira não atravessem o piso ao inclinar.
static func _planted_y(pitch: float) -> float:
    var c := cos(pitch)
    var s := sin(pitch)
    return maxf(FOOT_Y * c + (0.175 if s >= 0.0 else -0.295) * s,
        0.43 * c + (-0.19 if s >= 0.0 else -0.33) * s)


func _collapse() -> void:
    _falling = true
    var collapse := create_tween().set_parallel(true)
    collapse.set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
    collapse.set_pause_mode(Tween.TWEEN_PAUSE_BOUND)
    collapse.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
    collapse.tween_property(_body, "position", Vector3(0.094, 0.65, 0.075), 0.48)
    collapse.tween_property(_body, "rotation", Vector3(-0.21, 0.0, -0.29), 0.5)
    collapse.tween_property(_head, "rotation", Vector3(-0.24, 0.0, 0.09), 0.42).set_delay(0.08)
    collapse.tween_property(_drill, "position:z", DRILL_REST + 0.038, 0.45)
    # Freio de derivada contínua: começa na velocidade atual e termina em zero.
    var start := _spin
    var travel := _spin_rate * DRILL_BRAKE / 3.0
    collapse.tween_method(func(weight: float) -> void:
        _spin = start + travel * (1.0 - pow(1.0 - weight, 3.0))
        _drill.rotation.z = _spin
    , 0.0, 1.0, DRILL_BRAKE).set_trans(Tween.TRANS_LINEAR)
    for i in _legs.size():
        var leg: Node3D = _legs[i]
        var side := -1.0 if i < 2 else 1.0
        var front := -1.0 if (i & 1) == 0 else 1.0
        var fold := 0.48 * front
        var stop := Vector3(side * (0.60 + 0.025 * side), 0.0, front * 0.49 + 0.02)
        var delay := 0.0 if front < 0.0 else 0.085
        collapse.tween_method(_fold_tread.bind(leg, leg.position, leg.rotation.x, _tread_lift[i], stop, fold),
            0.0, 1.0, 0.43).set_delay(delay)
    collapse.tween_property(_lamp, "scale:y", 0.08, 0.20).set_delay(0.18)
    collapse.tween_callback(_lamp.hide).set_delay(0.38)
    collapse.tween_callback(_finish_collapse).set_delay(DEATH_SETTLE)


func _fold_tread(weight: float, leg: Node3D, start: Vector3, pitch: float, lift: float, stop: Vector3, fold: float) -> void:
    var angle := lerpf(pitch, fold, weight)
    var point := start.lerp(stop, weight)
    point.y = _planted_y(angle) + (1.0 - weight) * lift
    leg.position = point
    leg.rotation.x = angle


func _finish_collapse() -> void:
    _spin_rate = 0.0
    _death_finished = true


static func _part(parent: Node3D, label: String, offset: Vector3, mesh_index: int) -> Node3D:
    var pivot := Node3D.new()
    pivot.name = label
    pivot.position = offset
    parent.add_child(pivot)
    var model := MeshInstance3D.new()
    model.mesh = _shared_meshes[mesh_index]
    pivot.add_child(model)
    return pivot

static func _batch(emission: bool = false) -> SurfaceTool:
    var color_material := StandardMaterial3D.new()
    color_material.vertex_color_use_as_albedo = true
    color_material.roughness = 0.88
    if emission:
        color_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    surface.set_material(color_material)
    return surface

static func _cube(surface: SurfaceTool, center: Vector3, size: Vector3, color: Color, roll: float = 0.0) -> void:
    var cube := BoxMesh.new()
    cube.size = size
    var orientation := Basis(Vector3.BACK, roll)
    var arrays := cube.get_mesh_arrays()
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    surface.set_color(color)
    for index in order:
        surface.set_normal(orientation * normals[index])
        surface.add_vertex(center + orientation * points[index])

static func _build_meshes() -> void:
    var body := _batch()
    _cube(body, Vector3.ZERO, Vector3(1.12, 0.76, 1.18), BASALT)
    _cube(body, Vector3(0, 0.31, 0.12), Vector3(1.19, 0.24, 0.98), SLATE)
    _cube(body, Vector3(0, 0.48, 0.19), Vector3(0.83, 0.17, 0.74), DUST)
    _cube(body, Vector3(0, 0.27, -0.27), Vector3(0.92, 0.23, 0.31), BASALT)
    _cube(body, Vector3(0, 0.36, 0.49), Vector3(1.12, 0.17, 0.13), COPPER)
    for side in [-1.0, 1.0]:
        _cube(body, Vector3(side * 0.57, 0.06, 0.19), Vector3(0.19, 0.37, 0.75), SLATE)
        _cube(body, Vector3(side * 0.68, 0.10, 0.40), Vector3(0.06, 0.16, 0.19), COPPER)
        # Lascas escuras e rebites no remendo de ferro; mesmo lote da carapaça.
        _cube(body, Vector3(side * 0.665, 0.143, -0.106), Vector3(0.029, 0.083, 0.220), IRON)
        _cube(body, Vector3(side * 0.680, 0.153, -0.149), Vector3(0.022, 0.041, 0.046), EDGE)
    _cube(body, Vector3(-0.30, 0.50, 0.18), Vector3(0.21, 0.20, 0.25), SLATE)
    _cube(body, Vector3(-0.37, 0.59, 0.22), Vector3(0.09, 0.12, 0.10), EDGE)
    _cube(body, Vector3(0.25, 0.55, 0.37), Vector3(0.17, 0.11, 0.12), BASALT)
    _cube(body, Vector3(0.313, 0.574, 0.089), Vector3(0.142, 0.067, 0.135), ORE_GREY)
    _cube(body, Vector3(0.191, 0.568, 0.024), Vector3(0.096, 0.058, 0.112), SLATE)
    _shared_meshes.append(body.commit())

    var head := _batch()
    _cube(head, Vector3.ZERO, Vector3(0.91, 0.56, 0.53), SLATE)
    _cube(head, Vector3(0, 0.19, -0.12), Vector3(0.99, 0.15, 0.50), COPPER)
    _cube(head, Vector3(0, -0.07, -0.29), Vector3(0.69, 0.31, 0.14), IRON)
    for side in [-1.0, 1.0]:
        _cube(head, Vector3(side * 0.42, -0.13, -0.25), Vector3(0.19, 0.31, 0.36), BASALT)
        _cube(head, Vector3(side * 0.40, 0.08, -0.36), Vector3(0.13, 0.16, 0.14), EDGE)
        _cube(head, Vector3(side * 0.394, 0.209, -0.375), Vector3(0.122, 0.035, 0.019), PATINA)
        _cube(head, Vector3(side * 0.441, -0.192, -0.433), Vector3(0.087, 0.032, 0.018), ORE_GREY)
    _shared_meshes.append(head.commit())

    var auger := _batch()
    _cube(auger, Vector3(0, 0, -0.11), Vector3(0.42, 0.42, 0.32), IRON)
    for i in range(4):
        var radius := 0.59 - float(i) * 0.12
        var roll := float(i) * PI * 0.18
        var z := -0.24 - float(i) * 0.14
        _cube(auger, Vector3(0, 0, z), Vector3(radius, radius * 0.69, 0.22), COPPER, roll)
        var edge := Basis(Vector3.BACK, roll) * Vector3(radius * 0.40, 0, 0)
        _cube(auger, Vector3(0, 0, z - 0.05) + edge, Vector3(radius * 0.22, radius * 0.71, 0.11), EDGE, roll)
        # Marcas de usinagem na face dos anéis, dentro do AABB original da broca.
        var cut := Basis(Vector3.BACK, roll) * Vector3(-radius * 0.30, 0, 0)
        _cube(auger, Vector3(0, 0, z - 0.109) + cut, Vector3(radius * 0.14, radius * 0.49, 0.031), MACHINED_EDGE, roll)
    _cube(auger, Vector3(0, 0, -0.77), Vector3(0.12, 0.12, 0.20), DUST, PI * 0.25)
    var auger_mesh := auger.commit()
    _shared_meshes.append(auger_mesh)
    _drill_hit_bounds = auger_mesh.get_aabb()

    var tread := _batch()
    _cube(tread, Vector3(0, -0.12, 0), Vector3(0.31, 0.32, 0.34), SLATE)
    _cube(tread, Vector3(0, -0.34, -0.06), Vector3(0.37, 0.28, 0.47), BASALT)
    _cube(tread, Vector3(0, -0.35, -0.26), Vector3(0.31, 0.16, 0.14), COPPER)
    for side in [-1.0, 1.0]:
        _cube(tread, Vector3(side * 0.180, -0.363, -0.048), Vector3(0.020, 0.056, 0.151), PATINA)
    _shared_meshes.append(tread.commit())

    var eyes := _batch(true)
    for side in [-1.0, 1.0]:
        _cube(eyes, Vector3(side * 0.28, 0.10, -0.366), Vector3(0.13, 0.079, 0.036), CRACK)
    _shared_meshes.append(eyes.commit())
