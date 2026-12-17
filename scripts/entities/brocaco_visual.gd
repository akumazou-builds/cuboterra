extends Node3D
## Presentation only. Forward is local -Z; the base is at ground level.
## The owning encounter updates the pose only while the boss is active.

const BASALT := Color("#35333c")
const SLATE := Color("#58505b")
const DUST := Color("#7e7070")
const IRON := Color("#332a2b")
const COPPER := Color("#aa6040")
const EDGE := Color("#d88f57")
const CRACK := Color("#ffc879")

static var _shared_meshes: Array[ArrayMesh] = []
var _body: Node3D
var _head: Node3D
var _drill: Node3D
var _lamp: MeshInstance3D
var _legs: Array[Node3D] = []
var _stride := 0.0
var _spin := 0.0

func _ready() -> void:
    if _shared_meshes.is_empty():
        _build_meshes()
    _body = _part(self, "Carapace", Vector3(0.0, 0.94, 0.0), 0)
    _head = _part(_body, "Visor", Vector3(0.0, 0.17, -0.49), 1)
    _drill = _part(_head, "Borer", Vector3(0.0, -0.11, -0.22), 2)
    _lamp = _part(_head, "AmberEyes", Vector3.ZERO, 4).get_child(0) as MeshInstance3D
    for x in [-1.0, 1.0]:
        for z in [-1.0, 1.0]:
            _legs.append(_part(self, "Tread", Vector3(0.48 * x, 0.48, 0.40 * z), 3))

func set_pose(delta: float, motion: float, phase: StringName, phase_progress: float = 0.0) -> void:
    if not self.is_node_ready():
        return
    var step := clampf(motion, 0.0, 1.0)
    var progress := clampf(phase_progress, 0.0, 1.0)
    var pace := 1.4 + step * 10.0
    var spin_speed := 0.6 + step * 3.0
    var lean := 0.0
    var height := 0.94
    var head_pitch := 0.0
    var crouch := 0.0
    match phase:
        &"windup":
            spin_speed = lerpf(2.0, 24.0, progress)
            lean = lerpf(0.08, -0.16, progress)
            crouch = 0.14 * progress
            head_pitch = 0.14
        &"charge":
            spin_speed = 33.0
            pace = 16.0
            lean = -0.18
            crouch = 0.10
            step = maxf(step, 0.66)
        &"stunned":
            step = 0.0
            spin_speed = lerpf(3.0, 0.0, progress)
            head_pitch = -0.37 + sin(progress * TAU * 3.0) * 0.05
            crouch = 0.27
        &"recover":
            lean = -0.08 * (1.0 - progress)
            head_pitch = -0.28 * (1.0 - progress)
            crouch = 0.22 * (1.0 - progress)
        &"dead":
            step = 0.0
            spin_speed = 0.0
            lean = -0.30
            crouch = 0.38
    _stride = fposmod(_stride + maxf(delta, 0.0) * pace, TAU)
    _spin = fposmod(_spin + maxf(delta, 0.0) * spin_speed, TAU)
    var swing := sin(_stride) * step
    height += absf(swing) * 0.065 - crouch
    _body.position.y = height
    _body.rotation.x = lean
    _body.rotation.z = swing * 0.045
    _head.rotation.x = head_pitch
    _drill.rotation.z = _spin
    _drill.position.z = -0.22 - (0.10 * progress if phase == &"windup" else 0.0)
    _lamp.visible = phase != &"dead" and (phase != &"stunned" or fposmod(progress * 4.0, 1.0) < 0.55)
    _legs[0].rotation.x = swing * 0.55
    _legs[1].rotation.x = -swing * 0.55
    _legs[2].rotation.x = -swing * 0.55
    _legs[3].rotation.x = swing * 0.55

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
    _cube(body, Vector3(-0.30, 0.50, 0.18), Vector3(0.21, 0.20, 0.25), SLATE)
    _cube(body, Vector3(-0.37, 0.59, 0.22), Vector3(0.09, 0.12, 0.10), EDGE)
    _cube(body, Vector3(0.25, 0.55, 0.37), Vector3(0.17, 0.11, 0.12), BASALT)
    _shared_meshes.append(body.commit())

    var head := _batch()
    _cube(head, Vector3.ZERO, Vector3(0.91, 0.56, 0.53), SLATE)
    _cube(head, Vector3(0, 0.19, -0.12), Vector3(0.99, 0.15, 0.50), COPPER)
    _cube(head, Vector3(0, -0.07, -0.29), Vector3(0.69, 0.31, 0.14), IRON)
    for side in [-1.0, 1.0]:
        _cube(head, Vector3(side * 0.42, -0.13, -0.25), Vector3(0.19, 0.31, 0.36), BASALT)
        _cube(head, Vector3(side * 0.40, 0.08, -0.36), Vector3(0.13, 0.16, 0.14), EDGE)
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
    _cube(auger, Vector3(0, 0, -0.77), Vector3(0.12, 0.12, 0.20), DUST, PI * 0.25)
    _shared_meshes.append(auger.commit())

    var tread := _batch()
    _cube(tread, Vector3(0, -0.12, 0), Vector3(0.31, 0.32, 0.34), SLATE)
    _cube(tread, Vector3(0, -0.34, -0.06), Vector3(0.37, 0.28, 0.47), BASALT)
    _cube(tread, Vector3(0, -0.35, -0.26), Vector3(0.31, 0.16, 0.14), COPPER)
    _shared_meshes.append(tread.commit())

    var eyes := _batch(true)
    for side in [-1.0, 1.0]:
        _cube(eyes, Vector3(side * 0.28, 0.10, -0.366), Vector3(0.13, 0.079, 0.036), CRACK)
    _shared_meshes.append(eyes.commit())
