extends RefCounted
## Galhos fossilizados em renda cinza-jade. Um lote opaco por chunk.

const Grid = preload("res://scripts/voxel/voxel_chunk.gd")
const COLORS := [Color("#52615e"), Color("#637470"), Color("#748681"), Color("#8a9991")]
const VEIN := Color("#8b9b88")
const SQ := [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(1, 1), Vector2i(-1, 1)]
static var _material: StandardMaterial3D


## {cell: Vector3i dos pés, variant: int}; requer duas células livres na mesma coluna.
static func build(marks: Array) -> ArrayMesh:
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    var used := false
    for raw: Variant in marks:
        if not raw is Dictionary or not raw.get("cell") is Vector3i:
            continue
        var p: Vector3i = raw.cell
        if p.x < 0 or p.x >= Grid.SIZE or p.y < 0 or p.y >= Grid.HEIGHT - 1 or p.z < 0 or p.z >= Grid.SIZE:
            continue
        var seed: Variant = raw.get("variant", 0)
        var style: int = seed if seed is int else 0
        var yaw := float(style & 3) * PI * 0.5
        var basis := Transform3D(Basis(Vector3.UP, yaw), Vector3(p) + Vector3(0.5, 0.0, 0.5))
        _grove(s, basis, style)
        used = true
    if not used:
        return ArrayMesh.new()
    if _material == null:
        _material = StandardMaterial3D.new()
        _material.resource_name = "Jardim Petrificado | cinza-jade"
        _material.vertex_color_use_as_albedo = true
        _material.vertex_color_is_srgb = true
        _material.roughness = 1.0
        _material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    s.set_material(_material)
    s.index()
    return s.commit()


static func _grove(s: SurfaceTool, frame: Transform3D, style: int) -> void:
    var shift := 1 if style & 4 else -1
    var trim := (style >> 3) & 3
    var color := (style >> 5) & 3
    var core := Vector3i(15, 13, 15)
    var crown := Vector3i(17 + shift, 28, 14)
    _bough(s, frame, Vector3i(14, 0, 15), core, crown, 4, 3, 2, color)
    _bough(s, frame, core, Vector3i(10, 24, 15), Vector3i(7, 36 + trim, 15 + shift), 3, 2, 1, color + 1)
    _bough(s, frame, Vector3i(11, 23, 15), Vector3i(8, 28, 20), Vector3i(5, 34 + (trim & 1), 22), 2, 1, 1, color + 2)
    _bough(s, frame, crown, Vector3i(18, 39, 14 + shift), Vector3i(15 + shift, 47, 12), 2, 1, 1, color + 2)
    _bough(s, frame, crown, Vector3i(21, 35, 12), Vector3i(25, 41 + trim, 10 - shift), 2, 1, 1, color)
    _bough(s, frame, Vector3i(18, 23, 17), Vector3i(21, 29, 22), Vector3i(25, 34 + trim, 24), 2, 1, 1, color + 3)
    _bough(s, frame, Vector3i(6, 0, 17), Vector3i(9, 4, 16), Vector3i(13, 10, 15), 2, 2, 2, color + 1)
    _bough(s, frame, Vector3i(20, 0, 8), Vector3i(18, 4, 11), Vector3i(15, 9, 14), 2, 2, 2, color)
    _bough(s, frame, Vector3i(19, 0, 24), Vector3i(18, 5, 20), Vector3i(15, 9, 17), 2, 2, 2, color + 2)


static func _bough(s: SurfaceTool, frame: Transform3D, root: Vector3i, hinge: Vector3i, tip: Vector3i,
        width_root: int, width_hinge: int, width_tip: int, tone: int) -> void:
    var a := _ring(frame, root, width_root)
    var b := _ring(frame, hinge, width_hinge)
    var c := _ring(frame, tip, width_tip)
    for i in 4:
        var j := (i + 1) & 3
        var ink: Color = COLORS[(tone + i) & 3]
        _quad(s, a[i], a[j], b[j], b[i], ink.darkened(0.08))
        _quad(s, b[i], b[j], c[j], c[i], ink.lerp(VEIN, 0.19))
    _quad(s, c[0], c[1], c[2], c[3], VEIN.darkened(0.12 if width_tip == 1 else 0.21))


static func _ring(frame: Transform3D, center: Vector3i, r: int) -> PackedVector3Array:
    var ring := PackedVector3Array()
    for v: Vector2i in SQ:
        var p := center + Vector3i(v.x * r, 0, v.y * r)
        ring.append(frame * (Vector3(p) / 32.0 - Vector3(0.5, 0.0, 0.5)))
    return ring


static func _quad(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, ink: Color) -> void:
    _triangle(s, a, b, c, ink)
    _triangle(s, a, c, d, ink)


static func _triangle(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, ink: Color) -> void:
    s.set_color(ink)
    s.set_normal((c - a).cross(b - a).normalized())
    s.add_vertex(a)
    s.add_vertex(b)
    s.add_vertex(c)
