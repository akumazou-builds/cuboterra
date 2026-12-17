extends Node3D
## Altar de pedra e silhueta simbólica do arco. Sem mecânica ou colisão.
## Bits 0..5: três marcas da esquerda para a direita na frente, depois três atrás.

const FOOTPRINT := Vector3(0.57, 1.0, 0.72)
const STONE := Color("#4e5c5b")
const JADE := Color("#617b72")
const STONE_LIT := Color("#829287")
const SHADOW := Color("#3b494b")
const BRASS := Color("#a89470")
const MOSS := Color("#74866e")
const OPEN_STONE := Color("#95a899")
const PALLET := [
    Color("#daaf79"), Color("#a6ce83"), Color("#c0a8e4"),
    Color("#86cfc5"), Color("#d89764"), Color("#f1bd73"),
]

static var _parts: Array[ArrayMesh] = []
static var _socket: ArrayMesh
static var _seals: Array[ArrayMesh] = []
var _marks: Array[MeshInstance3D] = []
var _closed: MeshInstance3D
var _opened: MeshInstance3D
var _mask := 0
var _armed := false


func _ready() -> void:
    if _parts.is_empty():
        _make()
    _part(&"StoneAltar", Vector3.ZERO, _parts[0])
    _part(&"Arch", Vector3.ZERO, _parts[1])
    _closed = _part(&"ClosedArch", Vector3.ZERO, _parts[2])
    _opened = _part(&"OpenArch", Vector3.ZERO, _parts[3])
    for slot in 6:
        var x := float(slot % 3 - 1) * 0.365
        var z := -0.34 if slot < 3 else -0.015
        _marks.append(_part(StringName("Seal%d" % slot), Vector3(x, 0.91, z), _socket))
    _refresh()


## Pode receber estado antes ou depois de entrar na árvore. Não cria malhas aqui.
func set_ritual(mask: int, armed: bool) -> void:
    var clean := mask & 63
    if clean == _mask and armed == _armed:
        return
    _mask = clean
    _armed = armed
    if is_node_ready():
        _refresh()


func _refresh() -> void:
    _closed.visible = not _armed
    _opened.visible = _armed
    for i in _marks.size():
        _marks[i].mesh = _seals[i] if (_mask & (1 << i)) != 0 else _socket


func _part(label: StringName, at: Vector3, geo: ArrayMesh) -> MeshInstance3D:
    var p := MeshInstance3D.new()
    p.name = label
    p.position = at * FOOTPRINT
    p.scale = FOOTPRINT
    p.mesh = geo
    p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(p)
    return p


static func _make() -> void:
    var m := StandardMaterial3D.new()
    m.resource_name = "Odran | cinza-jade e sigilos"
    m.vertex_color_use_as_albedo = true
    m.vertex_color_is_srgb = true
    m.roughness = 0.97
    m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED

    var s := _surface(m)
    _box(s, Vector3(0.0, 0.135, -0.17), Vector3(1.47, 0.27, 0.96), SHADOW)
    _box(s, Vector3(0.0, 0.39, -0.17), Vector3(1.24, 0.34, 0.76), STONE)
    _box(s, Vector3(0.0, 0.585, -0.17), Vector3(1.36, 0.17, 0.90), JADE)
    _box(s, Vector3(0.0, 0.784, -0.17), Vector3(1.38, 0.25, 0.88), STONE_LIT)
    _box(s, Vector3(0.0, 0.709, -0.606), Vector3(1.18, 0.058, 0.025), BRASS)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.53, 0.37, -0.554), Vector3(0.14, 0.24, 0.048), MOSS)
        _box(s, Vector3(side * 0.61, 0.182, -0.587), Vector3(0.14, 0.09, 0.060), STONE_LIT)
    _parts.append(_finish(s))

    s = _surface(m)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.70, 0.54, 0.415), Vector3(0.22, 1.08, 0.32), STONE)
        _box(s, Vector3(side * 0.65, 1.24, 0.42), Vector3(0.24, 0.48, 0.32), JADE)
        _box(s, Vector3(side * 0.53, 1.56, 0.43), Vector3(0.30, 0.29, 0.30), STONE_LIT)
        _box(s, Vector3(side * 0.35, 1.76, 0.435), Vector3(0.32, 0.24, 0.31), JADE)
        _box(s, Vector3(side * 0.21, 1.90, 0.43), Vector3(0.30, 0.17, 0.30), STONE)
    _box(s, Vector3(0.0, 1.951, 0.425), Vector3(0.26, 0.18, 0.35), STONE_LIT)
    _parts.append(_finish(s))

    s = _surface(m)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.257, 0.93, 0.42), Vector3(0.494, 1.24, 0.145), SHADOW)
        _box(s, Vector3(side * 0.275, 0.98, 0.342), Vector3(0.36, 0.09, 0.05), JADE)
        _box(s, Vector3(side * 0.15, 1.51, 0.42), Vector3(0.28, 0.36, 0.15), STONE)
    _box(s, Vector3(0.0, 1.183, 0.318), Vector3(0.18, 0.20, 0.08), BRASS)
    _parts.append(_finish(s))

    s = _surface(m)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.574, 1.27, 0.249), Vector3(0.075, 0.34, 0.041), OPEN_STONE)
        _box(s, Vector3(side * 0.43, 1.55, 0.272), Vector3(0.15, 0.057, 0.034), OPEN_STONE)
        _box(s, Vector3(side * 0.27, 1.72, 0.279), Vector3(0.14, 0.048, 0.038), OPEN_STONE)
    _box(s, Vector3(0.0, 1.835, 0.263), Vector3(0.12, 0.071, 0.036), BRASS)
    _parts.append(_finish(s))

    s = _surface(m)
    _socket_base(s, false, SHADOW)
    _socket = _finish(s)
    for i in 6:
        s = _surface(m)
        _socket_base(s, true, PALLET[i])
        # Uma pedra elevada e linha clara distinguem a marca mesmo sem matiz.
        _box(s, Vector3(0.0, 0.095, 0.0), Vector3(0.152, 0.028, 0.155), PALLET[i])
        _box(s, Vector3(0.0, 0.116, -0.015), Vector3(0.093, 0.020, 0.083), PALLET[i].lightened(0.22))
        _seals.append(_finish(s))


static func _socket_base(s: SurfaceTool, filled: bool, tint: Color) -> void:
    var rim := BRASS if filled else JADE
    _box(s, Vector3(0.0, 0.026, 0.0), Vector3(0.253, 0.048, 0.254), SHADOW)
    for side in [-1, 1]:
        _box(s, Vector3(side * 0.107, 0.061, 0.0), Vector3(0.038, 0.03, 0.253), rim)
        _box(s, Vector3(0.0, 0.061, side * 0.107), Vector3(0.176, 0.03, 0.038), rim)
    _box(s, Vector3(0.0, 0.05 if not filled else 0.062, 0.0), Vector3(0.176, 0.016, 0.176), tint)


static func _surface(mat: StandardMaterial3D) -> SurfaceTool:
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    s.set_material(mat)
    return s


static func _finish(s: SurfaceTool) -> ArrayMesh:
    s.index()
    return s.commit()


static func _box(s: SurfaceTool, at: Vector3, dims: Vector3, tint: Color) -> void:
    var prim := BoxMesh.new()
    prim.size = dims
    var arrays := prim.get_mesh_arrays()
    var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
    var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
    var indices: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
    s.set_color(tint)
    for idx in indices:
        s.set_normal(normals[idx])
        s.add_vertex(at + vertices[idx])
