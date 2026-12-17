extends RefCounted
## Chaminés naturais de basalto e crostas de escória, sem luz ou atividade.
## Uma única malha estática, com cores de vértice, para cada chunk.

const Grid = preload("res://scripts/voxel/voxel_chunk.gd")
const PIXELS := 32.0
const BASALT := [
    Color("#473b40"), Color("#594148"), Color("#59484a"), Color("#363036"),
    Color("#5c4847"), Color("#483c40"), Color("#383035"), Color("#665450"),
]
const OCHRE := [
    Color("#925139"), Color("#a46245"), Color("#b77949"), Color("#965039"),
    Color("#a45a3d"), Color("#865047"), Color("#be8552"), Color("#90523d"),
]
const SLAG := [
    Color("#6f4341"), Color("#874534"), Color("#956040"), Color("#71383d"),
    Color("#7a4640"), Color("#a36747"), Color("#9c5f45"), Color("#71423b"),
]
const SOOT := Color("#32292d")
const THROAT := Color("#241e24")
static var _material: StandardMaterial3D


## marks = {cell: Vector3i dos pés (local XZ, Y absoluto), variant: int}.
## As chaminés ficam na mesma coluna e requerem dois voxels de ar nessa coluna.
static func build(marks: Array) -> ArrayMesh:
    var s := SurfaceTool.new()
    s.begin(Mesh.PRIMITIVE_TRIANGLES)
    var used := false
    for mark: Variant in marks:
        if not mark is Dictionary or not mark.get("cell") is Vector3i:
            continue
        var p: Vector3i = mark.cell
        if p.x < 0 or p.x >= Grid.SIZE or p.y < 0 or p.y >= Grid.HEIGHT - 1 or p.z < 0 or p.z >= Grid.SIZE:
            continue
        var style: Variant = mark.get("variant", 0)
        var variant: int = style if style is int else 0
        var yaw := float(variant & 3) * PI * 0.5
        var xform := Transform3D(Basis(Vector3.UP, yaw), Vector3(p) + Vector3(0.5, 0.0, 0.5))
        _chimney(s, xform, variant)
        _crust(s, xform, Vector3i(24, 0, 16), 4, 4 + ((variant >> 2) & 1), variant >> 5)
        _crust(s, xform, Vector3i(10, 0, 23), 5, 3 + ((variant >> 3) & 1), (variant >> 5) + 4)
        used = true
    if not used:
        return ArrayMesh.new()
    if _material == null:
        _material = StandardMaterial3D.new()
        _material.resource_name = "Fornalhas da Terra | basalto e escória"
        _material.vertex_color_use_as_albedo = true
        _material.vertex_color_is_srgb = true
        _material.roughness = 1.0
        _material.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
    s.set_material(_material)
    s.index()
    return s.commit()


static func _chimney(s: SurfaceTool, frame: Transform3D, variant: int) -> void:
    var lean := 1 if variant & 4 else -1
    var rise := 41 + ((variant >> 3) & 3)
    var key := (variant >> 5) & 7
    var bottom := _ring(frame, Vector3i(15, 0, 15), 8, 3)
    var joint := _ring(frame, Vector3i(15, 9, 15), 7, 3)
    var shoulder := _ring(frame, Vector3i(15 + lean, rise - 9, 15), 5, 2, key)
    var lip := _ring(frame, Vector3i(15 + lean, rise, 15), 6, 2, key + 1)
    var mouth := _ring(frame, Vector3i(15 + lean, rise - 1, 15), 3, 1, key)
    var throat := _ring(frame, Vector3i(15 + lean, rise - 11, 15), 2, 1)
    var soot_floor := _voxel(frame, Vector3i(15 + lean, rise - 11, 15))
    for i in 8:
        var index := (i + key) & 7
        var j := (i + 1) & 7
        var basalt: Color = BASALT[index]
        var rim: Color = OCHRE[index]
        _wall(s, bottom, joint, i, basalt.darkened(0.11))
        _wall(s, joint, shoulder, i, basalt)
        # Crosta âmbar descontínua, não um anel de lava ou uma chama ativa.
        _wall(s, shoulder, lip, i, basalt.lerp(rim, 0.24 if index & 1 else 0.55))
        _wall(s, lip, mouth, i, rim.lerp(SOOT, 0.34 if index & 1 else 0.19))
        _wall(s, mouth, throat, i, SOOT.lightened(0.05 if index & 2 else 0.0))
        _triangle(s, throat[i], throat[j], soot_floor, THROAT)


static func _crust(s: SurfaceTool, frame: Transform3D, at: Vector3i, radius: int, height: int, key: int) -> void:
    var bottom := _ring(frame, at, radius, 2)
    var top := _ring(frame, at + Vector3i(0, height, 0), radius - 1, 1, key)
    var cap := _voxel(frame, at + Vector3i(0, height + 1, 0))
    for i in 8:
        var j := (i + 1) & 7
        var ink: Color = SLAG[(i + key) & 7]
        _wall(s, bottom, top, i, ink.darkened(0.17))
        _triangle(s, top[i], top[j], cap, ink)


static func _ring(frame: Transform3D, at: Vector3i, r: int, clip: int, rim_key: int = -1) -> PackedVector3Array:
    var vertices := PackedVector3Array()
    var i := 0
    for point: Vector2i in [
        Vector2i(-r + clip, -r), Vector2i(r - clip, -r), Vector2i(r, -r + clip), Vector2i(r, r - clip),
        Vector2i(r - clip, r), Vector2i(-r + clip, r), Vector2i(-r, r - clip), Vector2i(-r, -r + clip),
    ]:
        var raised := 1 if rim_key >= 0 and ((i + rim_key) & 3) == 1 else 0
        vertices.append(_voxel(frame, at + Vector3i(point.x, raised, point.y)))
        i += 1
    return vertices


static func _voxel(frame: Transform3D, at: Vector3i) -> Vector3:
    return frame * (Vector3(at) / PIXELS - Vector3(0.5, 0.0, 0.5))


static func _wall(s: SurfaceTool, a: PackedVector3Array, b: PackedVector3Array, i: int, tint: Color) -> void:
    var j := (i + 1) & 7
    _triangle(s, a[i], a[j], b[j], tint)
    _triangle(s, a[i], b[j], b[i], tint)


static func _triangle(s: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, tint: Color) -> void:
    s.set_color(tint)
    s.set_normal((c - a).cross(b - a).normalized())
    s.add_vertex(a)
    s.add_vertex(b)
    s.add_vertex(c)
