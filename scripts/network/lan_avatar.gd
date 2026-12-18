extends Node3D
## Representação visual de outro jogador na LAN. Não tem corpo físico, luz,
## áudio, inventário, hitbox ou chamadas de rede.

const FOLLOW_RATE := 16.0
const SNAP_DISTANCE_SQ := 36.0
const POSITION_EPSILON_SQ := 0.000025
const ANGLE_EPSILON := 0.005
const COLORS: Array[Color] = [
    Color("#519b86"), Color("#cc8052"), Color("#7b8fcd"), Color("#c06e86"),
    Color("#bca550"), Color("#77a8bc"), Color("#a586c7"), Color("#909e52"),
    Color("#dd955a"), Color("#688abc"), Color("#b65e65"), Color("#589ba7"),
    Color("#ab8ebc"),
]
const PEER_ALPHABET := "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"

static var _meshes: Dictionary[int, ArrayMesh] = {}
static var _material: StandardMaterial3D

var _peer_id := 1
var _has_target := false
var _target_position := Vector3.ZERO
var _target_yaw := 0.0
var _model: MeshInstance3D
var _tag: Label3D


func _ready() -> void:
    if _material == null:
        _material = StandardMaterial3D.new()
        _material.vertex_color_use_as_albedo = true
        _material.vertex_color_is_srgb = true
        _material.roughness = 0.88
    _model = MeshInstance3D.new()
    _model.name = "Silhueta"
    _model.material_override = _material
    _model.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(_model)

    _tag = Label3D.new()
    _tag.name = "Identificador"
    _tag.position.y = 1.98
    _tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
    _tag.font_size = 28
    _tag.pixel_size = 0.0036
    _tag.outline_size = 8
    _tag.modulate = Color("#fff3dd")
    _tag.outline_modulate = Color("#24423b")
    _tag.visibility_range_end = 18.0
    add_child(_tag)

    _show_peer()
    visible = _has_target
    set_process(false)
    if _has_target:
        _arrive()


func set_peer(peer_id: int) -> void:
    if peer_id <= 0:
        return
    _peer_id = peer_id
    if is_instance_valid(_model):
        _show_peer()


func set_target(world_position: Vector3, yaw: float) -> void:
    if not world_position.is_finite() or not is_finite(yaw):
        return
    var first := not _has_target
    _has_target = true
    _target_position = world_position
    _target_yaw = wrapf(yaw, -PI, PI)
    if not is_node_ready():
        return
    visible = true
    if first or global_position.distance_squared_to(_target_position) >= SNAP_DISTANCE_SQ or _at_target():
        _arrive()
    else:
        set_process(true)


func _process(dt: float) -> void:
    # Só trabalha enquanto há um alvo ainda não atingido. Limita o peso
    # mesmo se a cena passar por uma atualização lenta.
    var weight := 1.0 - exp(-FOLLOW_RATE * clampf(dt, 0.0, 0.10))
    global_position = global_position.lerp(_target_position, weight)
    rotation.y = lerp_angle(rotation.y, _target_yaw, weight)
    if _at_target():
        _arrive()


func _at_target() -> bool:
    return (global_position.distance_squared_to(_target_position) <= POSITION_EPSILON_SQ
        and absf(angle_difference(rotation.y, _target_yaw)) <= ANGLE_EPSILON)


func _arrive() -> void:
    global_position = _target_position
    rotation.y = _target_yaw
    set_process(false)


func _show_peer() -> void:
    # ENet reserva 1 ao anfitrião. A cor não depende da ordem de entrada.
    # O código representa o ID inteiro, sem truncar, e distingue até os
    # convidados com cores iguais. Não usa nome real ou informação do aparelho.
    var mixed := _peer_id ^ (_peer_id >> 13)
    var index := 0 if _peer_id == 1 else 1 + posmod(mixed, COLORS.size() - 1)
    if not _meshes.has(index):
        _meshes[index] = _build_mesh(COLORS[index])
    _model.mesh = _meshes[index]
    _tag.text = "Jogador " + _peer_code(_peer_id)


static func _peer_code(peer_id: int) -> String:
    var code := ""
    while peer_id > 0:
        code = PEER_ALPHABET.substr(peer_id % PEER_ALPHABET.length(), 1) + code
        @warning_ignore("integer_division")
        peer_id = peer_id / PEER_ALPHABET.length()
    return code


static func _build_mesh(accent: Color) -> ArrayMesh:
    var surface := SurfaceTool.new()
    surface.begin(Mesh.PRIMITIVE_TRIANGLES)
    var wool := accent.darkened(0.22)
    var leather := Color("#41322d")
    var trousers := Color("#4b5363")
    var skin := Color("#c59067")
    _box(surface, Vector3(0, 1.54, 0), Vector3(0.39, 0.40, 0.35), skin)
    _box(surface, Vector3(0, 1.71, 0.008), Vector3(0.405, 0.10, 0.365), leather)
    _box(surface, Vector3(0, 1.02, 0), Vector3(0.34, 0.64, 0.244), wool)
    _box(surface, Vector3(0, 1.25, -0.129), Vector3(0.35, 0.13, 0.030), accent)
    _box(surface, Vector3(-0.11, 1.15, -0.143), Vector3(0.10, 0.14, 0.032), accent.lightened(0.15))
    _box(surface, Vector3(0, 0.755, -0.013), Vector3(0.35, 0.08, 0.264), leather)
    for side in [-1.0, 1.0]:
        _box(surface, Vector3(side * 0.247, 1.05, 0), Vector3(0.14, 0.47, 0.20), wool)
        _box(surface, Vector3(side * 0.247, 0.765, -0.007), Vector3(0.144, 0.14, 0.196), skin)
        _box(surface, Vector3(side * 0.089, 0.44, 0), Vector3(0.154, 0.56, 0.212), trousers)
        _box(surface, Vector3(side * 0.089, 0.096, -0.033), Vector3(0.166, 0.192, 0.28), leather)
        _box(surface, Vector3(side * 0.086, 1.56, -0.177), Vector3(0.052, 0.042, 0.014), leather)
    return surface.commit()


static func _box(surface: SurfaceTool, center: Vector3, dimensions: Vector3, color: Color) -> void:
    var cube := BoxMesh.new()
    cube.size = dimensions
    var data := cube.get_mesh_arrays()
    var verts: PackedVector3Array = data[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = data[Mesh.ARRAY_NORMAL]
    var indices: PackedInt32Array = data[Mesh.ARRAY_INDEX]
    for index in indices:
        surface.set_color(color)
        surface.set_normal(normals[index])
        surface.add_vertex(center + verts[index])
