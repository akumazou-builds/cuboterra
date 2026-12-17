extends RefCounted
## Raízes procedurais das grutas. Um lote estático opaco por chunk.
## Só apresentação: não escreve voxels, não cria nós, luzes nem colisores.

const Grid := preload("res://scripts/voxel/voxel_chunk.gd")
const CELL_PIXELS := 32.0
const ROOT_BARK := Color("#79523c")
const ROOT_EDGE := Color("#a57750")
const ROOT_FINE := Color("#875e43")
const MOSS_DARK := Color("#536240")
const MOSS_EDGE := Color("#808e54")
const DIRECTIONS := [Vector3i.BACK, Vector3i.RIGHT, Vector3i.FORWARD, Vector3i.LEFT]
const RING := [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, 1), Vector2i(1, -1)]
const FACE_LIGHT := [0.82, 1.0, 0.96, 0.89]

static var _material: StandardMaterial3D


## Sites: [{cell: Vector3i local com Y absoluto, support: Vector3i rumo
## à rocha, variant: int opcional}]. Todos os vértices ficam na célula.
## Construir no upload da malha, não no loop do jogador.
static func build(sites: Array) -> ArrayMesh:
    var tool := SurfaceTool.new()
    tool.begin(Mesh.PRIMITIVE_TRIANGLES)
    var added := false
    for raw: Variant in sites:
        if not raw is Dictionary or not raw.get("cell") is Vector3i or not raw.get("support") is Vector3i:
            continue
        var cell: Vector3i = raw.cell
        var support: Vector3i = raw.support
        if cell.x < 0 or cell.x >= Grid.SIZE or cell.z < 0 or cell.z >= Grid.SIZE or cell.y < 0 or cell.y >= Grid.HEIGHT:
            continue
        if support != Vector3i.UP and support not in DIRECTIONS:
            continue
        var variant: int = int(raw.get("variant", 0))
        var facing: Vector3i = DIRECTIONS[(variant >> 1) & 3] if support == Vector3i.UP else support
        var frame := Transform3D(Basis(Vector3(facing.z, 0, -facing.x), Vector3.UP, Vector3(facing)),
            Vector3(cell) + Vector3(0.5, 0.0, 0.5))
        if support == Vector3i.UP:
            _ceiling(tool, frame, variant)
        else:
            _wall(tool, frame, variant)
        added = true
    if not added:
        return ArrayMesh.new()
    if _material == null:
        _material = StandardMaterial3D.new()
        _material.vertex_color_use_as_albedo = true
        _material.roughness = 0.94
    tool.set_material(_material)
    tool.index()
    return tool.commit()


static func _ceiling(tool: SurfaceTool, frame: Transform3D, variant: int) -> void:
    var bend := 1 if variant & 1 else -1
    var offset := ((variant >> 3) & 3) - 1
    var length := (variant >> 5) & 3
    var trunk: Array[Vector3i] = [
        Vector3i(16 + offset, 32, 16),
        Vector3i(16 + offset, 26, 16),
        Vector3i(16 + bend * 3, 24, 17),
        Vector3i(16 + bend * 3, 17, 18),
        Vector3i(16 + bend * 6, 14, 18),
        Vector3i(16 + bend * 6, 5 + length, 17),
    ]
    _strand(tool, frame, trunk, [4, 4, 3, 3, 2, 1], ROOT_BARK, false)
    _strand(tool, frame, [trunk[2], Vector3i(15 - bend * 4, 19, 12), Vector3i(15 - bend * 7, 10 + length, 12)],
        [2, 2, 1], ROOT_FINE)
    _strand(tool, frame, [trunk[3], Vector3i(16 + bend * 4, 14, 23), Vector3i(15 + bend * 3, 8 + length, 25)],
        [2, 1, 1], ROOT_EDGE)
    _tuft(tool, frame, Vector3i(10 + offset, 28, 18), Vector3i(5, 4, 5), MOSS_DARK)
    _tuft(tool, frame, Vector3i(13 + offset, 26, 20), Vector3i(4, 4, 4), MOSS_EDGE)
    if variant & 8:
        _tuft(tool, frame, Vector3i(17 + offset, 30, 19), Vector3i(4, 2, 6), MOSS_DARK)


static func _wall(tool: SurfaceTool, frame: Transform3D, variant: int) -> void:
    var bend := 1 if variant & 1 else -1
    var offset := ((variant >> 4) & 3) - 1
    var x := 15 + offset
    var trunk: Array[Vector3i] = [
        Vector3i(x, 31, 30),
        Vector3i(x, 24, 29),
        Vector3i(x + bend * 5, 21, 28),
        Vector3i(x + bend * 5, 14, 28),
        Vector3i(x + bend * 8, 10, 28),
        Vector3i(x + bend * 8, 5 + ((variant >> 2) & 3), 28),
    ]
    _strand(tool, frame, trunk, [2, 3, 3, 2, 2, 1], ROOT_BARK)
    _strand(tool, frame, [trunk[1], Vector3i(x - bend * 4, 18, 29), Vector3i(x - bend * 8, 10, 28)],
        [2, 2, 1], ROOT_FINE)
    _strand(tool, frame, [trunk[3], Vector3i(x + bend * 3, 11, 26), Vector3i(x + bend * 3, 7, 26)],
        [2, 1, 1], ROOT_EDGE)
    _tuft(tool, frame, Vector3i(x - 4, 23, 29), Vector3i(4, 4, 3), MOSS_DARK)
    _tuft(tool, frame, Vector3i(x + 2, 21, 28), Vector3i(4, 3, 4), MOSS_EDGE)
    if variant & 8:
        _tuft(tool, frame, Vector3i(x - 1, 20, 29), Vector3i(3, 3, 3), MOSS_DARK)


## Anéis quadrados e estreitos, com cotovelos curtos em vez de curvas suaves.
static func _strand(tool: SurfaceTool, frame: Transform3D, path: Array[Vector3i], widths: Array[int],
        bark: Color, cap_top: bool = true) -> void:
    var a := _ring(frame, path[0], widths[0])
    if cap_top:
        _quad(tool, a[3], a[2], a[1], a[0], bark.lightened(0.10))
    var n := path.size() - 1
    for i in range(1, path.size()):
        var b := _ring(frame, path[i], widths[i])
        var tone := bark.lerp(ROOT_EDGE, 0.22 * float(i) / float(n))
        for side in 4:
            var next := (side + 1) & 3
            var face: float = FACE_LIGHT[side]
            _quad(tool, a[side], a[next], b[next], b[side],
                Color(tone.r * face, tone.g * face, tone.b * face))
        a = b
    _quad(tool, a[0], a[1], a[2], a[3], bark.lerp(ROOT_EDGE, 0.4))


static func _ring(frame: Transform3D, point: Vector3i, width: int) -> PackedVector3Array:
    var ring := PackedVector3Array()
    for corner: Vector2i in RING:
        ring.append(_point(frame, point + Vector3i(corner.x * width, 0, corner.y * width)))
    return ring


## Grumo pequeno de musgo, no mesmo material e lote da casca.
static func _tuft(tool: SurfaceTool, frame: Transform3D, low: Vector3i, size: Vector3i, color: Color) -> void:
    var high := low + size
    var a := PackedVector3Array()
    var b := PackedVector3Array()
    for corner: Vector2i in RING:
        var x := low.x if corner.x < 0 else high.x
        var z := low.z if corner.y < 0 else high.z
        a.append(_point(frame, Vector3i(x, high.y, z)))
        b.append(_point(frame, Vector3i(x, low.y, z)))
    _quad(tool, a[3], a[2], a[1], a[0], color.lightened(0.14))
    _quad(tool, b[0], b[1], b[2], b[3], color.darkened(0.19))
    for side in 4:
        var next := (side + 1) & 3
        _quad(tool, a[side], a[next], b[next], b[side], color)


static func _point(frame: Transform3D, pixel: Vector3i) -> Vector3:
    return frame * (Vector3(pixel) / CELL_PIXELS - Vector3(0.5, 0.0, 0.5))


static func _quad(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
    tool.set_color(color)
    _tri(tool, a, b, c)
    _tri(tool, a, c, d)


static func _tri(tool: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
    var normal := (c - a).cross(b - a).normalized()
    tool.set_normal(normal)
    tool.add_vertex(a)
    tool.add_vertex(b)
    tool.add_vertex(c)
