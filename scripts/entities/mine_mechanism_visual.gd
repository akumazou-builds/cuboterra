extends Node3D
## Props da Mina do Sino Partido. Só apresentação: sem física, luz ou polling.
## Origem no chão, centro em X/Z. A grade com rotação Y=0 está no plano XY.
## Portão ativo = aberto. Pedestal ativo = artefato disponível.

const STONE := Color("#635766")
const CUT_STONE := Color("#a28e93")
const IRON := Color("#886f66")
const BRONZE := Color("#b67b50")
const IVORY := Color("#ffe0a1")
const TERRA := Color("#885451")

static var _bell_mesh: ArrayMesh
static var _gate_mesh: ArrayMesh
static var _plinth_mesh: ArrayMesh
static var _key_mesh: ArrayMesh
static var _seal_mesh: ArrayMesh
var _kind: StringName = &""
var _active := false
var _prop: MeshInstance3D


func configure(kind: StringName, active: bool = false) -> void:
    if kind != &"gate" and kind != &"key" and kind != &"seal":
        push_error("Visual de mecanismo inválido: %s" % kind)
        return
    if _kind != kind:
        _kind = kind
        if self.is_node_ready():
            _build_visual()
    set_active(active)


func _ready() -> void:
    _build_visual()


func set_active(active: bool) -> void:
    _active = active
    if is_instance_valid(_prop):
        _prop.visible = not active if _kind == &"gate" else active


## Pode ser instanciada em MultiMesh; a origem está no centro da célula.
## Corpo oco em degraus. A abertura muda de lado a cada aro e expõe o badalo.
static func bell_mesh() -> ArrayMesh:
    if _bell_mesh != null:
        return _bell_mesh
    var batch := _batch()
    _voxel(batch, Vector3(0,-0.28,0), Vector3(0.48,0.56,0.48), IRON)
    _voxel(batch, Vector3(0,-0.65,0), Vector3(1.64,0.28,1.64), BRONZE)
    _voxel(batch, Vector3(0,-2.04,0), Vector3(0.16,2.64,0.16), TERRA)
    _voxel(batch, Vector3(0,-3.37,0), Vector3(0.57,0.51,0.57), Color("#f6ac53"))
    var y := -0.79
    for row in [[1.08,0.28,Color("#e1a056"),0.0],[1.23,0.18,Color("#f8be62"),0.0],
            [1.23,0.42,BRONZE,0.31],[1.23,0.46,Color("#be6e37"),0.15],
            [1.38,0.42,Color("#ac562e"),-0.05],[1.55,0.24,Color("#743c32"),0.08],
            [1.83,0.32,Color("#f5ab4d"),0.25],[1.83,0.13,Color("#9e5430"),0.38]]:
        var r: float = row[0]
        var h: float = row[1]
        var tint: Color = row[2]
        var split: float = row[3]
        y -= h*0.5
        for side_z in [-1.0,1.0]:
            _voxel(batch,Vector3(0,y,side_z*(r-0.12)),Vector3(r*2,h,0.24),tint.darkened(0.2))
        _voxel(batch,Vector3(-r+0.12,y,0),Vector3(0.24,h,r*2-0.48),tint.darkened(0.1))
        for side in [-1.0,1.0]:
            var lip: float = split + side*(0.12 if split != 0.0 else 0.0)
            var edge: float = side*(r-0.24)
            _voxel(batch,Vector3(r-0.12,y,(lip+edge)*0.5),Vector3(0.24,h,absf(edge-lip)),tint)
        y -= h*0.5
    _bell_mesh = batch.commit()
    return _bell_mesh


static func gate_mesh() -> ArrayMesh:
    if _gate_mesh == null:
        var parts := _batch()
        for x in [-0.34, 0.0, 0.34]:
            _voxel(parts, Vector3(x, 0, 0), Vector3(0.092, 1.0, 0.15), IRON)
        for y in [-0.36, 0.36]:
            _voxel(parts, Vector3(0, y, 0), Vector3(1.0, 0.105, 0.18), BRONZE)
            for z in [-0.101, 0.101]:
                _voxel(parts, Vector3(0, y, z), Vector3(0.085, 0.085, 0.035), IVORY)
        _gate_mesh = parts.commit()
    return _gate_mesh


func _build_visual() -> void:
    for node in get_children():
        remove_child(node)
        node.queue_free()
    _prop = null
    if _kind == &"":
        return
    if _kind == &"gate":
        _prop = _instance("Grade", gate_mesh())
        _prop.position.y = 0.5
    else:
        _build_pedestal_meshes()
        _instance("Pedestal", _plinth_mesh)
        _prop = _instance("Chave" if _kind == &"key" else "Selo", _key_mesh if _kind == &"key" else _seal_mesh)
    set_active(_active)


func _instance(label: String, mesh: ArrayMesh) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.name = label
    instance.mesh = mesh
    instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(instance)
    return instance


static func _build_pedestal_meshes() -> void:
    if _plinth_mesh != null:
        return
    var plinth := _batch()
    _voxel(plinth, Vector3(0, 0.065, 0), Vector3(0.72, 0.13, 0.72), STONE)
    _voxel(plinth, Vector3(0, 0.153, 0), Vector3(0.55, 0.085, 0.55), CUT_STONE)
    _voxel(plinth, Vector3(0, 0.20, 0), Vector3(0.23, 0.035, 0.23), TERRA)
    _plinth_mesh = plinth.commit()

    # Chave vazada deitada, com haste e dois dentes assimétricos.
    var key := _batch(true)
    for x in [-0.225, -0.015]:
        _voxel(key, Vector3(x, 0.269, 0), Vector3(0.064, 0.075, 0.245), IVORY)
    for z in [-0.094, 0.094]:
        _voxel(key, Vector3(-0.12, 0.27, z), Vector3(0.15, 0.076, 0.054), BRONZE)
    _voxel(key, Vector3(0.127, 0.27, 0), Vector3(0.224, 0.076, 0.065), IVORY)
    _voxel(key, Vector3(0.202, 0.27, 0.078), Vector3(0.073, 0.076, 0.094), BRONZE)
    _voxel(key, Vector3(0.103, 0.27, 0.05), Vector3(0.053, 0.076, 0.045), BRONZE)
    _key_mesh = key.commit()

    # Selo erguido de contorno quadrado, com sino escalonado dos dois lados.
    var seal := _batch(true)
    _voxel(seal, Vector3(0, 0.37, 0), Vector3(0.27, 0.27, 0.105), BRONZE, PI * 0.25)
    _voxel(seal, Vector3(0, 0.37, 0), Vector3(0.221, 0.221, 0.12), TERRA, PI * 0.25)
    for z in [-0.071, 0.071]:
        _voxel(seal, Vector3(0, 0.428, z), Vector3(0.062, 0.043, 0.029), IVORY)
        _voxel(seal, Vector3(0, 0.392, z), Vector3(0.104, 0.046, 0.030), IVORY)
        _voxel(seal, Vector3(0, 0.356, z), Vector3(0.143, 0.035, 0.031), IVORY)
        _voxel(seal, Vector3(0, 0.316, z), Vector3(0.036, 0.031, 0.029), IVORY)
    _seal_mesh = seal.commit()


static func _batch(unshaded: bool = false) -> SurfaceTool:
    var material := StandardMaterial3D.new()
    material.vertex_color_use_as_albedo = true
    material.roughness = 0.88
    if unshaded:
        material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    surface.set_material(material)
    return surface


static func _voxel(surface: SurfaceTool, center: Vector3, size: Vector3, tint: Color, tilt: float = 0.0) -> void:
    var box := BoxMesh.new()
    box.size = size
    var arrays := box.get_mesh_arrays()
    var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var order: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    var turn := Basis(Vector3.BACK, tilt)
    surface.set_color(tint)
    for index in order:
        surface.set_normal(turn * normals[index])
        surface.add_vertex(center + turn * points[index])
